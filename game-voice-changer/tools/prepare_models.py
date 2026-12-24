"""Build the app's fast model files from the published MeanVC2 ONNX graphs.

    python tools/prepare_models.py --out models

1. Download the published graphs at a pinned revision and check their SHA-256.
2. Unpack the int8-stored weights (the published graphs unpack them on every call).
3. Split each decoder in two: `voice_*.onnx` holds everything that depends only on the
   target voice and runs once per voice; `decoder_*.onnx` is what runs in real time.
4. Quantize the matrix multiplications to int8. The 7-bit weight range avoids overflow on
   CPUs without VNNI (Ryzen 5000 and older, Intel 10th gen and older). The vocoder stays in
   floating point: it is cheap to run and int8 adds audible noise to it (5 dB spectral error).

Needs: numpy, onnx, onnxruntime.
"""

from __future__ import annotations

import argparse
import hashlib
import shutil
import urllib.request
from pathlib import Path

import numpy as np
import onnx
from onnx import helper, numpy_helper

REPO = "https://huggingface.co/moonbox-dev/MeanVC2-ONNX/resolve/efb0d9bcca3c96511e7a120d2f0f10d73d479610/int8"
SOURCES = {
    "content_80ms.onnx": "74466705219e625223b0584b5aced1fd0bdf1188149c4c09b5a9b1a029d9ff3c",
    "content_160ms.onnx": "b0fbc32e871eb5fc8d2d5919ca0e53f7ee2840065e0990316bcc181e27203af4",
    "dit_40ms.onnx": "ae5ecb1c244f2e667385a139860dfeea4b87c1abc17c3599b5cfd3b8ad8022fe",
    "dit_120ms.onnx": "1d2bb292220ac718efba40cf4fdf8175d330efd6273970774038b46a35682dea",
    "vocoder.onnx": "8f1153cee321abc3e684744390f0f1c41848c9fa0038af34fc9be2ef0f4fc0f2",
}
PRESETS = {"fast": ("content_80ms", "dit_40ms"), "quality": ("content_160ms", "dit_120ms")}


def fetch(name: str, folder: Path) -> Path:
    path = folder / name
    if not path.exists():
        print("downloading", name, flush=True)
        part = path.with_suffix(".part")
        with urllib.request.urlopen(f"{REPO}/{name}", timeout=60) as src, open(part, "wb") as dst:
            shutil.copyfileobj(src, dst, 1 << 20)
        part.replace(path)
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest != SOURCES[name]:
        path.unlink()
        raise SystemExit(f"{name}: checksum mismatch ({digest})")
    return path


def unpack_weights(model: onnx.ModelProto) -> None:
    """Replace every DequantizeLinear of a stored weight by the float weight itself."""
    graph = model.graph
    constants = {t.name: t for t in graph.initializer}
    for node in graph.node:
        if node.op_type == "Constant" and node.attribute[0].name == "value":
            constants[node.output[0]] = node.attribute[0].t
    kept, added = [], []
    for node in graph.node:
        if node.op_type != "DequantizeLinear" or not all(i in constants for i in node.input if i):
            kept.append(node)
            continue
        q, scale = (numpy_helper.to_array(constants[node.input[i]]) for i in (0, 1))
        zero = numpy_helper.to_array(constants[node.input[2]]) if len(node.input) > 2 else np.zeros_like(scale, q.dtype)
        axis = next((a.i for a in node.attribute if a.name == "axis"), 1)
        if scale.ndim == 1 and scale.size > 1:
            shape = [1] * q.ndim
            shape[axis] = -1
            scale, zero = scale.reshape(shape), zero.reshape(shape)
        weight = (q.astype(np.float32) - zero.astype(np.float32)) * scale.astype(np.float32)
        added.append(numpy_helper.from_array(weight.astype(np.float32), node.output[0]))
    del graph.node[:]
    graph.node.extend(kept)
    graph.initializer.extend(added)
    drop_unused(graph)


def drop_unused(graph) -> None:
    needed = {o.name for o in graph.output}
    keep = []
    for node in reversed(graph.node):
        if any(o in needed for o in node.output):
            keep.append(node)
            needed.update(node.input)
    keep.reverse()
    del graph.node[:]
    graph.node.extend(keep)
    initializers = [t for t in graph.initializer if t.name in needed]
    del graph.initializer[:]
    graph.initializer.extend(initializers)


def split_voice(model: onnx.ModelProto) -> tuple[onnx.ModelProto, onnx.ModelProto]:
    """Return (voice graph: spk -> memory, decoder graph: memory + the rest -> outputs)."""
    from onnx import shape_inference

    graph = model.graph
    static = {t.name for t in graph.initializer} | {""}
    origin: dict[str, str] = {name: "static" for name in static}
    for value in graph.input:
        origin.setdefault(value.name, "voice" if value.name == "spk" else "live")
    voice_nodes = []
    for node in graph.node:
        kinds = {origin[i] for i in node.input}
        kind = "live" if "live" in kinds else "voice" if "voice" in kinds else "static"
        if kind == "voice":
            voice_nodes.append(node)
        for output in node.output:
            origin[output] = kind
    crossing = []
    for node in graph.node:
        if any(origin[o] == "live" for o in node.output):
            for name in node.input:
                if origin[name] == "voice" and name not in crossing:
                    crossing.append(name)

    types = {v.name: v for v in shape_inference.infer_shapes(model).graph.value_info}
    spk = next(v for v in graph.input if v.name == "spk")
    types["spk"] = spk
    computed = [n for n in crossing if n != "spk"]
    # Voice-derived integers are shapes; every float tensor is real voice data.
    infos = [helper.make_tensor_value_info(n, types[n].type.tensor_type.elem_type, None) for n in computed]

    voice, decoder = onnx.ModelProto(), onnx.ModelProto()
    voice.CopyFrom(model)
    decoder.CopyFrom(model)
    del voice.graph.input[:], voice.graph.output[:]
    voice.graph.input.append(spk)
    voice.graph.output.extend(infos)
    drop_unused(voice.graph)

    voice_outputs = {o for n in voice_nodes for o in n.output}
    live = [n for n in decoder.graph.node if not any(o in voice_outputs for o in n.output)]
    del decoder.graph.node[:]
    decoder.graph.node.extend(live)
    decoder.graph.input.extend(infos)
    if "spk" not in crossing:
        inputs = [v for v in decoder.graph.input if v.name != "spk"]
        del decoder.graph.input[:]
        decoder.graph.input.extend(inputs)
    drop_unused(decoder.graph)
    print("  voice graph outputs:", computed, "| spk still live:", "spk" in crossing)
    return voice, decoder


def quantize(model: onnx.ModelProto, path: Path) -> None:
    from onnxruntime.quantization import QuantType, quantize_dynamic

    quantize_dynamic(
        model, str(path), op_types_to_quantize=["MatMul", "Gemm"], per_channel=True, reduce_range=True,
        weight_type=QuantType.QInt8, extra_options={"MatMulConstBOnly": True},
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", type=Path, default=Path("models"))
    parser.add_argument("--cache", type=Path, default=Path("model-sources"))
    parser.add_argument("--float", action="store_true", help="skip int8 quantization (for comparisons)")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    args.cache.mkdir(parents=True, exist_ok=True)

    def save(model, name, keep_float=False):
        if args.float or keep_float:
            onnx.save(model, str(args.out / name))
        else:
            quantize(model, args.out / name)
        print(f"  {name}: {(args.out / name).stat().st_size / 1e6:.1f} MB", flush=True)

    def load(name):
        model = onnx.load(str(fetch(name, args.cache)))
        unpack_weights(model)
        return model

    for preset, (content, decoder) in PRESETS.items():
        print(preset)
        save(load(f"{content}.onnx"), f"content_{preset}.onnx")
        voice, live = split_voice(load(f"{decoder}.onnx"))
        onnx.save(voice, str(args.out / f"voice_{preset}.onnx"))
        save(live, f"decoder_{preset}.onnx")
    save(load("vocoder.onnx"), "vocoder.onnx", keep_float=True)


if __name__ == "__main__":
    main()
