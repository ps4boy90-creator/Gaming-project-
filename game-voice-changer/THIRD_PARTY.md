# Third-party software in Game Voice Changer

| What | By | Licence |
|---|---|---|
| MeanVC2 voice conversion models | ASLP-lab, github.com/ASLP-lab/MeanVC2 | Apache-2.0 |
| ONNX export of those models | Moonbox, huggingface.co/moonbox-dev/MeanVC2-ONNX | Apache-2.0 |
| Voice-analysis model (`speaker.onnx`, downloaded when you add your first voice) | Adapted by Moonbox from Microsoft UniSpeech WavLM-Large speaker verification, github.com/microsoft/UniSpeech | CC BY-SA 3.0 |
| Built-in voices and practice sentences, made with Kokoro-82M | hexgrad, huggingface.co/hexgrad/Kokoro-82M | Apache-2.0 |
| ONNX Runtime | Microsoft | MIT |
| PyTorch, used to train voices | PyTorch contributors | BSD-3-Clause |
| RVC v2 method and pretrained models (downloaded for graphics-card voices) | RVC-Project, github.com/RVC-Project/Retrieval-based-Voice-Conversion-WebUI | MIT |
| ContentVec speech encoder (downloaded for graphics-card voices) | Kaizhi Qian et al., github.com/auspicious3000/contentvec | MIT |
| RMVPE pitch tracker (downloaded for graphics-card voices) | Haojie Wei et al., github.com/Dream-High/RMVPE | Apache-2.0 |
| CUDA libraries (downloaded for graphics-card voices) | NVIDIA | NVIDIA CUDA Toolkit EULA |
| Qt and PySide6 | The Qt Company | LGPL-3.0 |
| PyAV, with FFmpeg | PyAV developers, FFmpeg developers | BSD-3-Clause, LGPL-3.0 |
| PortAudio, sounddevice | PortAudio community, Matthias Geier | MIT |
| libsndfile, soundfile | Erik de Castro Lopo, Bastian Bechtold | LGPL-2.1, BSD-3-Clause |
| NumPy | NumPy developers | BSD-3-Clause |
| pycaw, comtypes | Andre Miras, Thomas Heller | MIT |

Changes made to the MeanVC2 models (`tools/prepare_models.py`): stored int8 weights were unpacked, the
part that depends only on the target voice was split into its own file, and the encoder and decoder
were quantized to int8. Nothing was retrained. The original decoder weights are included in half precision
as well, as the starting point when the app trains itself on a voice you upload.

VB-CABLE (vb-audio.com/Cable) is donationware by VB-Audio. It is not included here: the app downloads it
from VB-Audio when you press Install.

The authors of MeanVC2 ask that voices only be used with the consent of the people they belong to, and
never for impersonation, fraud or misleading recordings.
