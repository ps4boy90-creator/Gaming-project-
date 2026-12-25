"""The networks behind graphics-card voices.

A voice trained on the graphics card uses RVC v2 (Retrieval-based Voice Conversion, MIT,
github.com/RVC-Project/Retrieval-based-Voice-Conversion-WebUI) at 48 kHz:

    speech -> ContentEncoder (what is said) ----+
           -> PitchTracker (melody) ------------+-> Synthesizer (one trained voice) -> speech

These are compact versions of the original networks with the same weight names, so the published
base models load directly: ContentVec (MIT), RMVPE (Apache-2.0) and the RVC v2 pretrained pair
(MIT). `Discriminator` is only used in training.
"""

from __future__ import annotations

import math

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from torch.nn.utils.parametrizations import weight_norm

RATE = 48000
HOP = 480               # one frame = 10 ms
SPEC_FFT = 2048
SEGMENT = 36            # frames per training example (0.36 s)
SLOPE = 0.1


# -- what is said ---------------------------------------------------------------------------


class ContentEncoder(nn.Module):
    """ContentVec (HuBERT base): 16 kHz speech -> 768 numbers per 20 ms."""

    def __init__(self):
        super().__init__()
        layout = [(10, 5), (3, 2), (3, 2), (3, 2), (3, 2), (2, 2), (2, 2)]
        self.convs = nn.ModuleList(
            nn.Conv1d(1 if i == 0 else 512, 512, k, s, bias=False) for i, (k, s) in enumerate(layout))
        self.first_norm = nn.GroupNorm(512, 512)
        self.norm = nn.LayerNorm(512)
        self.project = nn.Linear(512, 768)
        self.position = nn.Conv1d(768, 768, 128, padding=64, groups=16)
        self.input_norm = nn.LayerNorm(768)
        self.layers = nn.ModuleList(ContentLayer() for _ in range(12))

    def forward(self, speech: torch.Tensor) -> torch.Tensor:
        x = speech[:, None]
        for i, conv in enumerate(self.convs):
            x = conv(x)
            x = F.gelu(self.first_norm(x) if i == 0 else x)
        x = self.project(self.norm(x.transpose(1, 2)))
        x = self.input_norm(x + F.gelu(self.position(x.transpose(1, 2))[..., :-1]).transpose(1, 2))
        for layer in self.layers:
            x = layer(x)
        return x

    @classmethod
    def load(cls, path) -> "ContentEncoder":
        old = torch.load(path, map_location="cpu", weights_only=True)
        new = {}
        for i in range(7):
            new[f"convs.{i}.weight"] = old[f"feature_extractor.conv_layers.{i}.conv.weight"]
        renames = {"first_norm": "feature_extractor.conv_layers.0.layer_norm", "norm": "layer_norm",
                   "project": "feature_projection.projection", "input_norm": "encoder.layer_norm"}
        if "feature_projection.layer_norm.weight" in old:
            renames["norm"] = "feature_projection.layer_norm"
        for i in range(12):
            at = f"encoder.layers.{i}"
            renames |= {f"layers.{i}.{a}": f"{at}.{b}" for a, b in (
                ("query", "attention.q_proj"), ("key", "attention.k_proj"), ("value", "attention.v_proj"),
                ("out", "attention.out_proj"), ("norm1", "layer_norm"), ("norm2", "final_layer_norm"),
                ("wide", "feed_forward.intermediate_dense"), ("narrow", "feed_forward.output_dense"))}
        for name, source in renames.items():
            for part in ("weight", "bias"):
                new[f"{name}.{part}"] = old[f"{source}.{part}"]
        conv = "encoder.pos_conv_embed.conv."
        g, v = (old.get(conv + a, old.get(conv + b)) for a, b in (
            ("weight_g", "parametrizations.weight.original0"), ("weight_v", "parametrizations.weight.original1")))
        new["position.weight"] = v * (g / v.norm(dim=(0, 1), keepdim=True))
        new["position.bias"] = old[conv + "bias"]
        model = cls()
        model.load_state_dict({k: v.float() for k, v in new.items()})
        return model.eval()


class ContentLayer(nn.Module):
    def __init__(self):
        super().__init__()
        self.query, self.key, self.value, self.out = (nn.Linear(768, 768) for _ in range(4))
        self.norm1, self.norm2 = nn.LayerNorm(768), nn.LayerNorm(768)
        self.wide, self.narrow = nn.Linear(768, 3072), nn.Linear(3072, 768)

    def forward(self, x):
        split = lambda y: y.view(*y.shape[:2], 12, 64).transpose(1, 2)
        y = F.scaled_dot_product_attention(split(self.query(x)), split(self.key(x)), split(self.value(x)))
        x = self.norm1(x + self.out(y.transpose(1, 2).flatten(2)))
        return self.norm2(x + self.narrow(F.gelu(self.wide(x))))


# -- melody ---------------------------------------------------------------------------------


def _mel_bank(rate: int, n_fft: int, bands: int, low: float, high: float, htk: bool) -> torch.Tensor:
    """librosa.filters.mel with Slaney normalisation."""
    if htk:
        to_mel, to_hz = (lambda f: 2595 * np.log10(1 + f / 700)), (lambda m: 700 * (10 ** (m / 2595) - 1))
    else:
        step, knee, log_step = 200 / 3, 1000.0, np.log(6.4) / 27
        to_mel = lambda f: np.where(f < knee, f / step, knee / step + np.log(np.maximum(f, 1e-9) / knee) / log_step)
        to_hz = lambda m: np.where(m < knee / step, m * step, knee * np.exp(log_step * (m - knee / step)))
    edges = to_hz(np.linspace(to_mel(np.float64(low)), to_mel(np.float64(high)), bands + 2))
    bins = np.arange(n_fft // 2 + 1) * rate / n_fft
    up = (bins - edges[:-2, None]) / np.diff(edges)[:-1, None]
    down = (edges[2:, None] - bins) / np.diff(edges)[1:, None]
    bank = np.maximum(0, np.minimum(up, down)) * (2 / (edges[2:] - edges[:-2]))[:, None]
    return torch.from_numpy(bank.astype(np.float32))


class _ConvBlock(nn.Module):
    def __init__(self, inputs, outputs):
        super().__init__()
        layers = []
        for a in (inputs, outputs):
            layers += [nn.Conv2d(a, outputs, 3, 1, 1, bias=False), nn.BatchNorm2d(outputs), nn.ReLU()]
        self.conv = nn.Sequential(*layers)
        if inputs != outputs:
            self.shortcut = nn.Conv2d(inputs, outputs, 1)

    def forward(self, x):
        return self.conv(x) + (self.shortcut(x) if hasattr(self, "shortcut") else x)


class _Down(nn.Module):
    def __init__(self, inputs, outputs, pool):
        super().__init__()
        self.conv = nn.ModuleList(_ConvBlock(inputs if i == 0 else outputs, outputs) for i in range(4))
        self.pool = pool

    def forward(self, x):
        for conv in self.conv:
            x = conv(x)
        return (x, F.avg_pool2d(x, 2)) if self.pool else x


class _Up(nn.Module):
    def __init__(self, inputs, outputs):
        super().__init__()
        self.conv1 = nn.Sequential(
            nn.ConvTranspose2d(inputs, outputs, 3, 2, 1, 1, bias=False), nn.BatchNorm2d(outputs), nn.ReLU())
        self.conv2 = nn.ModuleList(_ConvBlock(outputs * 2 if i == 0 else outputs, outputs) for i in range(4))

    def forward(self, x, skip):
        x = torch.cat((self.conv1(x), skip), 1)
        for conv in self.conv2:
            x = conv(x)
        return x


class _Holder(nn.Module):
    """Groups modules under a name, to match the names in the published weights."""

    def __init__(self, **modules):
        super().__init__()
        for name, module in modules.items():
            setattr(self, name, module)


class PitchTracker(nn.Module):
    """RMVPE: 16 kHz speech -> pitch in Hz per 10 ms, 0 where there is none."""

    def __init__(self):
        super().__init__()
        sizes = [1, 16, 32, 64, 128, 256]
        self.unet = _Holder(
            encoder=_Holder(bn=nn.BatchNorm2d(1), layers=nn.ModuleList(
                _Down(a, b, True) for a, b in zip(sizes, sizes[1:]))),
            intermediate=_Holder(layers=nn.ModuleList(_Down(256 if i == 0 else 512, 512, False) for i in range(4))),
            decoder=_Holder(layers=nn.ModuleList(_Up(512 >> i, 256 >> i) for i in range(5))))
        self.cnn = nn.Conv2d(16, 3, 3, 1, 1)
        self.fc = nn.Sequential(_Holder(gru=nn.GRU(384, 256, 1, batch_first=True, bidirectional=True)), nn.Linear(512, 360))
        self.register_buffer("bank", _mel_bank(16000, 1024, 128, 30, 8000, htk=True), persistent=False)
        self.register_buffer("window", torch.hann_window(1024), persistent=False)
        self.register_buffer("cents", F.pad(20 * torch.arange(360) + 1997.3794084376191, (4, 4)), persistent=False)

    def forward(self, speech: torch.Tensor, threshold: float = 0.03) -> torch.Tensor:
        """`speech` [samples] -> [samples // 160 + 1]"""
        spectrum = torch.stft(speech.float()[None], 1024, 160, 1024, self.window.float(), center=True, return_complex=True)
        mel = torch.log(torch.clamp(self.bank.float() @ spectrum.abs(), min=1e-5))
        frames = mel.shape[-1]
        x = F.pad(mel, (0, -frames % 32)).transpose(1, 2)[:, None].to(self.cnn.weight.dtype)
        x, skips = self.unet.encoder.bn(x), []
        for layer in self.unet.encoder.layers:
            skip, x = layer(x)
            skips.append(skip)
        for layer in self.unet.intermediate.layers:
            x = layer(x)
        for layer in self.unet.decoder.layers:
            x = layer(x, skips.pop())
        x = self.cnn(x).transpose(1, 2).flatten(2)
        chance = torch.sigmoid(self.fc[1](self.fc[0].gru(x)[0]))[0, :frames].float()
        # A weighted average around the most likely of 360 pitches, 20 cents apart.
        best = chance.argmax(1, keepdim=True)
        near = best + torch.arange(9, device=best.device)
        weight = F.pad(chance, (4, 4)).gather(1, near)
        cents = (weight * self.cents.float()[near]).sum(1) / weight.sum(1)
        return torch.where(chance.max(1).values > threshold, 10 * 2 ** (cents / 1200), 0.0)

    @classmethod
    def load(cls, path) -> "PitchTracker":
        model = cls()
        model.load_state_dict(torch.load(path, map_location="cpu", weights_only=True))
        return model.eval()


def fill_gaps(pitch: np.ndarray) -> np.ndarray:
    """Draw straight lines through the parts without pitch; the synthesizer expects one everywhere."""
    voiced = pitch > 0
    if not voiced.any():
        return pitch
    return np.interp(np.arange(len(pitch)), np.flatnonzero(voiced), pitch[voiced]).astype(np.float32)


def pitch_class(pitch: torch.Tensor) -> torch.Tensor:
    """Pitch in Hz -> one of 255 steps on the mel scale."""
    low, high = (1127 * math.log(1 + f / 700) for f in (50.0, 1100.0))
    mel = 1127 * torch.log(1 + pitch / 700)
    step = torch.where(mel > 0, (mel - low) * 254 / (high - low) + 1, mel)
    return step.clamp(1, 255).round().long()


# -- the voice ------------------------------------------------------------------------------


def _wn(module):
    return weight_norm(module)


class _Norm(nn.Module):
    def __init__(self, channels):
        super().__init__()
        self.gamma, self.beta = nn.Parameter(torch.ones(channels)), nn.Parameter(torch.zeros(channels))

    def forward(self, x):
        return F.layer_norm(x.transpose(1, 2), self.gamma.shape, self.gamma, self.beta, 1e-5).transpose(1, 2)


class _Attention(nn.Module):
    """Two heads with learned embeddings for the ten nearest positions on each side."""

    WINDOW = 10

    def __init__(self, channels):
        super().__init__()
        self.conv_q, self.conv_k, self.conv_v, self.conv_o = (nn.Conv1d(channels, channels, 1) for _ in range(4))
        self.emb_rel_k = nn.Parameter(torch.zeros(1, 2 * self.WINDOW + 1, channels // 2))
        self.emb_rel_v = nn.Parameter(torch.zeros(1, 2 * self.WINDOW + 1, channels // 2))

    def forward(self, x, mask):
        batch, channels, length = x.shape
        size = channels // 2
        q, k, v = (conv(x).view(batch, 2, size, length).transpose(2, 3) for conv in (self.conv_q, self.conv_k, self.conv_v))
        q = q / math.sqrt(size)
        place = torch.arange(length, device=x.device)
        apart = (place[None] - place[:, None]).clamp(-self.WINDOW - 1, self.WINDOW + 1) + self.WINDOW + 1
        near_k, near_v = (F.pad(e[0], (0, 0, 1, 1))[apart] for e in (self.emb_rel_k, self.emb_rel_v))
        scores = q @ k.transpose(-2, -1) + torch.einsum("bhld,lmd->bhlm", q, near_k)
        weight = torch.softmax(scores.masked_fill(mask == 0, -1e4), -1)
        out = weight @ v + torch.einsum("bhlm,lmd->bhld", weight, near_v)
        return self.conv_o(out.transpose(2, 3).reshape(batch, channels, length))


class _FeedForward(nn.Module):
    def __init__(self, channels, wide):
        super().__init__()
        self.conv_1, self.conv_2 = nn.Conv1d(channels, wide, 3, padding=1), nn.Conv1d(wide, channels, 3, padding=1)

    def forward(self, x, mask):
        return self.conv_2(torch.relu(self.conv_1(x * mask)) * mask) * mask


class _Text(nn.Module):
    """Content and pitch -> where the voice's hidden representation should be."""

    def __init__(self):
        super().__init__()
        self.emb_phone, self.emb_pitch = nn.Linear(768, 192), nn.Embedding(256, 192)
        self.encoder = _Holder(
            attn_layers=nn.ModuleList(_Attention(192) for _ in range(6)),
            norm_layers_1=nn.ModuleList(_Norm(192) for _ in range(6)),
            ffn_layers=nn.ModuleList(_FeedForward(192, 768) for _ in range(6)),
            norm_layers_2=nn.ModuleList(_Norm(192) for _ in range(6)))
        self.proj = nn.Conv1d(192, 384, 1)

    def forward(self, content, steps, mask):
        x = F.leaky_relu((self.emb_phone(content) + self.emb_pitch(steps)) * math.sqrt(192), SLOPE).transpose(1, 2) * mask
        both = mask[:, :, None] * mask[..., None]
        e = self.encoder
        for attention, norm1, wide, norm2 in zip(e.attn_layers, e.norm_layers_1, e.ffn_layers, e.norm_layers_2):
            x = norm1(x + attention(x, both))
            x = norm2(x + wide(x, mask))
        return (self.proj(x * mask) * mask).chunk(2, 1)


class _WaveNet(nn.Module):
    def __init__(self, layers):
        super().__init__()
        self.cond_layer = _wn(nn.Conv1d(256, 384 * layers, 1))
        self.in_layers = nn.ModuleList(_wn(nn.Conv1d(192, 384, 5, padding=2)) for _ in range(layers))
        self.res_skip_layers = nn.ModuleList(
            _wn(nn.Conv1d(192, 384 if i < layers - 1 else 192, 1)) for i in range(layers))

    def forward(self, x, mask, who):
        total = 0
        for i, (layer, last, side) in enumerate(zip(
                self.in_layers, self.res_skip_layers, self.cond_layer(who).chunk(len(self.in_layers), 1))):
            a, b = (layer(x) + side).chunk(2, 1)
            y = last(torch.tanh(a) * torch.sigmoid(b))
            if i < len(self.in_layers) - 1:
                y, skip = y.chunk(2, 1)
                x, total = (x + y) * mask, total + skip
            else:
                total = total + y
        return total * mask


class _Posterior(nn.Module):
    """Only for training: the hidden representation of real speech."""

    def __init__(self):
        super().__init__()
        self.pre, self.enc, self.proj = nn.Conv1d(SPEC_FFT // 2 + 1, 192, 1), _WaveNet(16), nn.Conv1d(192, 384, 1)

    def forward(self, spectrum, mask, who):
        mean, log = (self.proj(self.enc(self.pre(spectrum) * mask, mask, who)) * mask).chunk(2, 1)
        return (mean + torch.randn_like(mean) * torch.exp(log)) * mask, log


class _Coupling(nn.Module):
    def __init__(self):
        super().__init__()
        self.pre, self.enc, self.post = nn.Conv1d(96, 192, 1), _WaveNet(3), nn.Conv1d(192, 96, 1)

    def forward(self, x, mask, who, back):
        a, b = x.chunk(2, 1)
        shift = self.post(self.enc(self.pre(a) * mask, mask, who)) * mask
        return torch.cat((a, (b - shift) * mask if back else shift + b * mask), 1)


class _Flow(nn.Module):
    def __init__(self):
        super().__init__()
        self.flows = nn.ModuleList(_Coupling() if i % 2 == 0 else nn.Identity() for i in range(8))

    def forward(self, x, mask, who, back=False):
        for flow in (reversed(self.flows[::2]) if back else self.flows[::2]):
            x = flow(x.flip(1), mask, who, True) if back else flow(x, mask, who, False).flip(1)
        return x


class _Residual(nn.Module):
    def __init__(self, channels, size):
        super().__init__()
        self.convs1 = nn.ModuleList(
            _wn(nn.Conv1d(channels, channels, size, dilation=d, padding=(size - 1) * d // 2)) for d in (1, 3, 5))
        self.convs2 = nn.ModuleList(_wn(nn.Conv1d(channels, channels, size, padding=(size - 1) // 2)) for _ in range(3))

    def forward(self, x):
        for a, b in zip(self.convs1, self.convs2):
            x = x + b(F.leaky_relu(a(F.leaky_relu(x, SLOPE)), SLOPE))
        return x


class _Wave(nn.Module):
    """Hidden representation and pitch -> sound."""

    RATES, KERNELS = (12, 10, 2, 2), (24, 20, 4, 4)

    def __init__(self):
        super().__init__()
        self.m_source = _Holder(l_linear=nn.Linear(1, 1))
        self.conv_pre, self.cond = nn.Conv1d(192, 512, 7, padding=3), nn.Conv1d(256, 512, 1)
        self.ups, self.noise_convs, self.resblocks = nn.ModuleList(), nn.ModuleList(), nn.ModuleList()
        for i, (rate, kernel) in enumerate(zip(self.RATES, self.KERNELS)):
            channels = 256 >> i
            self.ups.append(_wn(nn.ConvTranspose1d(channels * 2, channels, kernel, rate, (kernel - rate) // 2)))
            stride = math.prod(self.RATES[i + 1:])
            self.noise_convs.append(
                nn.Conv1d(1, channels, stride * 2, stride, stride // 2) if stride > 1 else nn.Conv1d(1, channels, 1))
            self.resblocks.extend(_Residual(channels, size) for size in (3, 7, 11))
        self.conv_post = nn.Conv1d(32, 1, 7, padding=3, bias=False)

    def tone(self, pitch):
        """A sine that follows the pitch, and noise where there is none."""
        with torch.no_grad():
            pitch = pitch.float()
            turns = pitch[..., None] / RATE * torch.arange(1, HOP + 1, device=pitch.device)
            ends = torch.fmod(turns[..., -1] + 0.5, 1.0) - 0.5
            start = F.pad(ends.double().cumsum(1).fmod(1.0).float()[:, :-1], (1, 0))
            sine = torch.sin(2 * math.pi * (turns + start[..., None])).flatten(1) * 0.1
            voiced = (pitch > 0).float().repeat_interleave(HOP, 1)
            noise = torch.randn_like(sine) * torch.where(voiced > 0, 0.003, 0.1 / 3)
            return (sine * voiced + noise)[:, None]

    def forward(self, x, pitch, who):
        source = self.m_source.l_linear(self.tone(pitch).transpose(1, 2).to(self.conv_pre.weight.dtype))
        source = torch.tanh(source).transpose(1, 2)
        x = self.conv_pre(x) + self.cond(who)
        for i, up in enumerate(self.ups):
            x = up(F.leaky_relu(x, SLOPE)) + self.noise_convs[i](source)
            x = sum(block(x) for block in self.resblocks[3 * i: 3 * i + 3]) / 3
        return torch.tanh(self.conv_post(F.leaky_relu(x)))


class Synthesizer(nn.Module):
    """One trained voice."""

    def __init__(self, training_parts: bool = True, speakers: int = 109):
        super().__init__()
        self.enc_p, self.dec, self.flow, self.emb_g = _Text(), _Wave(), _Flow(), nn.Embedding(speakers, 256)
        if training_parts:
            self.enc_q = _Posterior()

    def who(self, batch: int) -> torch.Tensor:
        return self.emb_g(torch.zeros(batch, dtype=torch.long, device=self.emb_g.weight.device))[..., None]

    def forward(self, content, pitch, spectrum, frames):
        """Training: returns (sound of a random piece, where each piece starts, hidden values for the loss)."""
        who = self.who(len(content))
        places = torch.arange(content.shape[1], device=content.device)[None]
        mask = (places < frames[:, None])[:, None].to(content.dtype)
        mean, log = self.enc_p(content, pitch_class(pitch), mask)
        z, log_real = self.enc_q(spectrum, mask, who)
        flowed = self.flow(z, mask, who)
        start = (torch.rand(len(content), device=content.device) * (frames - SEGMENT + 1)).long()
        index = start[:, None] + torch.arange(SEGMENT, device=content.device)[None]
        piece = z.gather(2, index[:, None].expand(-1, z.shape[1], -1))
        return self.dec(piece, pitch.gather(1, index), who), start, (flowed, log_real, mean, log, mask)

    @torch.no_grad()
    def speak(self, content, pitch, skip: int = 0, frames: int | None = None) -> torch.Tensor:
        """Live: sound for `frames` frames after the first `skip`; everything before is context."""
        who = self.who(1)
        frames = content.shape[1] - skip if frames is None else frames
        mask = torch.ones_like(content[:, None, :, 0])
        mean, log = self.enc_p(content, pitch_class(pitch), mask)
        head = max(skip - 24, 0)
        z = (mean + torch.exp(log) * torch.randn_like(mean) * 0.66666)[..., head:]
        z = self.flow(z, mask[..., head:], who, back=True)[..., skip - head: skip - head + frames]
        return self.dec(z, pitch[:, skip: skip + frames], who)[:, 0]

    def load_base(self, path) -> "Synthesizer":
        self.load_state_dict(torch.load(path, map_location="cpu", weights_only=True)["model"])
        return self


class _Scale(nn.Module):
    def __init__(self):
        super().__init__()
        layout = [(1, 16, 15, 1, 1), (16, 64, 41, 4, 4), (64, 256, 41, 4, 16), (256, 1024, 41, 4, 64),
                  (1024, 1024, 41, 4, 256), (1024, 1024, 5, 1, 1)]
        self.convs = nn.ModuleList(_wn(nn.Conv1d(a, b, k, s, k // 2, groups=g)) for a, b, k, s, g in layout)
        self.conv_post = _wn(nn.Conv1d(1024, 1, 3, padding=1))

    def forward(self, x):
        return _judge(self, x)


class _Period(nn.Module):
    def __init__(self, period):
        super().__init__()
        self.period = period
        sizes = [1, 32, 128, 512, 1024, 1024]
        self.convs = nn.ModuleList(
            _wn(nn.Conv2d(a, b, (5, 1), (3 if i < 4 else 1, 1), (2, 0))) for i, (a, b) in enumerate(zip(sizes, sizes[1:])))
        self.conv_post = _wn(nn.Conv2d(1024, 1, (3, 1), padding=(1, 0)))

    def forward(self, x):
        x = F.pad(x, (0, -x.shape[-1] % self.period), "reflect")
        return _judge(self, x.unflatten(2, (-1, self.period)))


def _judge(net, x):
    seen = []
    for conv in net.convs:
        x = F.leaky_relu(conv(x), SLOPE)
        seen.append(x)
    seen.append(net.conv_post(x))
    return seen


class Discriminator(nn.Module):
    """Tells real recordings from the synthesizer's output. Training makes it fail."""

    def __init__(self):
        super().__init__()
        self.discriminators = nn.ModuleList([_Scale(), *(_Period(p) for p in (2, 3, 5, 7, 11, 17, 23, 37))])

    def forward(self, x) -> list[list[torch.Tensor]]:
        return [net(x) for net in self.discriminators]

    load_base = Synthesizer.load_base


# -- losses ---------------------------------------------------------------------------------


class Spectra(nn.Module):
    """Spectrogram for the posterior encoder and mel spectrogram for the loss."""

    def __init__(self):
        super().__init__()
        self.register_buffer("window", torch.hann_window(SPEC_FFT))
        self.register_buffer("bank", _mel_bank(RATE, SPEC_FFT, 128, 0, RATE / 2, htk=False))

    def spectrum(self, wave: torch.Tensor) -> torch.Tensor:
        edge = (SPEC_FFT - HOP) // 2
        padded = F.pad(wave[:, None].float(), (edge, edge), "reflect")[:, 0]
        bins = torch.stft(padded, SPEC_FFT, HOP, SPEC_FFT, self.window, center=False, return_complex=True)
        return torch.sqrt(bins.real.square() + bins.imag.square() + 2e-7)

    def mel(self, spectrum: torch.Tensor) -> torch.Tensor:
        return torch.log(torch.clamp(self.bank @ spectrum, min=2e-6))


def judge_loss(real, fake) -> torch.Tensor:
    return sum((1 - r[-1].float()).square().mean() + f[-1].float().square().mean() for r, f in zip(real, fake))


def voice_losses(real, fake) -> tuple[torch.Tensor, torch.Tensor]:
    """(how well the judge was fooled, how different the judge's inner view of both is)."""
    fooled = sum((1 - f[-1].float()).square().mean() for f in fake)
    alike = 2 * sum((r.float().detach() - f.float()).abs().mean() for a, b in zip(real, fake) for r, f in zip(a, b))
    return fooled, alike


def hidden_loss(hidden) -> torch.Tensor:
    flowed, log_real, mean, log, mask = (x.float() for x in hidden)
    kl = log - log_real - 0.5 + 0.5 * (flowed - mean).square() * torch.exp(-2 * log)
    return (kl * mask).sum() / mask.sum()
