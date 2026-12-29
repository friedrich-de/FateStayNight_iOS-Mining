// Checks of shiori_sound.h, the arithmetic of the engine's sound output, with made-up sounds:
//
//   mkdir -p build && c++ -std=c++17 -O2 -Wall -Wextra engine/sound/sound_test.cpp -o build/sound_test && build/sound_test
#include "shiori_sound.h"

#include <cstdio>
#include <random>

using shiori::sound::Kernel;
using shiori::sound::Limiter;

namespace {

constexpr double Pi = 3.14159265358979323846;
int checks = 0, failures = 0;

void check(bool good, const char *what, double value) {
    ++checks;
    if (!good) ++failures;
    std::printf("%s %s: %.4g\n", good ? "ok  " : "FAIL", what, value);
}

// A tone in stereo, the right side at half the volume of the left.
std::vector<float> tone(double hertz, double rate, size_t count, double volume) {
    std::vector<float> out(count * 2);
    for (size_t i = 0; i < count; ++i) {
        const double v = volume * std::sin(2 * Pi * hertz * double(i) / rate);
        out[i * 2] = float(v);
        out[i * 2 + 1] = float(v / 2);
    }
    return out;
}

// How far a sound's left side is from being a pure tone of this frequency, in decibels below it.
double impurity(const std::vector<float> &sound, double hertz, double rate, size_t from, size_t to) {
    double ss = 0, cc = 0, sc = 0, ys = 0, yc = 0;
    for (size_t i = from; i < to; ++i) {
        const double s = std::sin(2 * Pi * hertz * double(i) / rate), c = std::cos(2 * Pi * hertz * double(i) / rate);
        ss += s * s, cc += c * c, sc += s * c, ys += sound[i * 2] * s, yc += sound[i * 2] * c;
    }
    const double det = ss * cc - sc * sc, a = (ys * cc - yc * sc) / det, b = (yc * ss - ys * sc) / det;
    double rest = 0, whole = 0;
    for (size_t i = from; i < to; ++i) {
        const double fit = a * std::sin(2 * Pi * hertz * double(i) / rate) + b * std::cos(2 * Pi * hertz * double(i) / rate);
        rest += (sound[i * 2] - fit) * (sound[i * 2] - fit);
        whole += fit * fit;
    }
    return 10 * std::log10(rest / whole + 1e-30);
}

double loudness(const std::vector<float> &sound, size_t from, size_t to) {
    double sum = 0;
    for (size_t i = from; i < to; ++i) sum += double(sound[i * 2]) * sound[i * 2];
    return 10 * std::log10(2 * sum / double(to - from) + 1e-30);
}

std::vector<float> resampled(const std::vector<float> &in, double from, double to) {
    const Kernel kernel(from / to);
    std::vector<float> out;
    for (size_t i = 0;; ++i) {
        const double place = (Kernel::Half - 1) + double(i) * from / to;
        const size_t index = size_t(place);
        if ((index + Kernel::Half + 1) * 2 > in.size()) return out;
        float l, r;
        kernel.at(&in[(index - (Kernel::Half - 1)) * 2], place - double(index), l, r);
        out.push_back(l);
        out.push_back(r);
    }
}

void rates() {
    struct Case { double hertz, from, to, impure; const char *what; };
    for (const Case &c : {Case{300, 22050, 48000, -70, "300 Hz of a voice, brought to 48,000 Hz, stays pure (dB)"},
                          Case{3000, 22050, 48000, -70, "3,000 Hz of a voice (dB)"},
                          Case{9000, 22050, 48000, -65, "9,000 Hz of a voice (dB)"},
                          Case{9000, 22050, 44100, -65, "9,000 Hz of a voice at 44,100 Hz (dB)"},
                          Case{15000, 44100, 48000, -65, "15,000 Hz of the music (dB)"},
                          Case{9000, 48000, 44100, -65, "9,000 Hz of a sound of 48,000 Hz at 44,100 Hz (dB)"}}) {
        const auto out = resampled(tone(c.hertz, c.from, 20000, 0.8), c.from, c.to);
        const size_t n = out.size() / 2;
        const double level = loudness(out, 100, n - 100) - 20 * std::log10(0.8);
        const double impure = impurity(out, c.hertz, c.to, 100, n - 100);
        check(impure < c.impure, c.what, impure);
        check(std::abs(level) < 0.2, "  and as loud as it was (dB)", level);
    }
    // A tone the lower rate cannot hold must go, not come back as another.
    const auto folded = resampled(tone(23000, 48000, 20000, 0.8), 48000, 44100);
    check(loudness(folded, 100, folded.size() / 2 - 100) < -60, "a tone too high for the output is gone (dB)",
          loudness(folded, 100, folded.size() / 2 - 100));
}

void quiet() {
    // Below the ceiling: the same values, later.
    std::mt19937 random(1);
    std::uniform_real_distribution<float> any(-0.96f, 0.96f);
    std::vector<float> in(48000 * 2);
    for (float &v : in) v = any(random);
    auto out = in;
    Limiter limiter;
    limiter.prepare(48000);
    limiter.process(out.data(), out.size() / 2);
    const size_t late = size_t(limiter.delay()) * 2;
    size_t changed = 0;
    for (size_t i = late; i < out.size(); ++i) changed += out[i] != in[i - late];
    check(changed == 0, "a mix below the ceiling comes out value for value (values changed)", double(changed));
    check(late / 2 == 240, "frames held back at 48,000 Hz", double(late / 2));
}

void loud() {
    // A voice's worth of bursts, up to 1.6 times full scale.
    std::mt19937 random(2);
    std::uniform_real_distribution<double> any(0, 1);
    const size_t count = 48000 * 4;
    std::vector<float> in(count * 2);
    double volume = 0.3;
    for (size_t i = 0; i < count; ++i) {
        if (i % 4800 == 0) volume = 0.2 + 1.4 * any(random);
        const double t = double(i) / 48000;
        const double v = volume * (0.7 * std::sin(2 * Pi * 220 * t) + 0.3 * std::sin(2 * Pi * 1730 * t));
        in[i * 2] = float(v);
        in[i * 2 + 1] = float(0.6 * v);
    }
    auto whole = in;
    Limiter limiter;
    limiter.prepare(48000);
    limiter.process(whole.data(), count);
    const size_t late = size_t(limiter.delay());
    double highest = 0, step = 0, before = -1, apart = 0;
    for (size_t i = late; i < count; ++i) {
        highest = std::max(highest, double(std::abs(whole[i * 2])));
        const double was = in[(i - late) * 2];
        if (std::abs(was) < 0.05) continue; // too small to divide by
        const double gain = whole[i * 2] / was;
        apart = std::max(apart, std::abs(double(whole[i * 2 + 1]) / in[(i - late) * 2 + 1] - gain));
        if (before >= 0) step = std::max(step, std::abs(gain - before));
        before = gain;
    }
    check(highest <= Limiter::Ceiling + 1e-5, "a mix past full scale stays below the ceiling", highest);
    check(highest > Limiter::Ceiling - 0.01, "  and is not turned down further than it must", highest);
    check(step < 0.05, "  the volume glides, the longest step between two frames read", step);
    check(apart < 1e-3, "  both sides are turned down alike", apart);

    // In pieces of any size, as the system asks for them: the same.
    auto pieces = in;
    Limiter other;
    other.prepare(48000);
    for (size_t at = 0; at < count;) {
        const size_t n = std::min(count - at, size_t(1 + any(random) * 700));
        other.prepare(48000);
        other.process(&pieces[at * 2], n);
        at += n;
    }
    check(pieces == whole, "in pieces of any size the same comes out", double(pieces == whole));
}

void barely() {
    // What went wrong before: a tone a hair past full scale lost a quarter of every peak.
    const auto in = tone(440, 48000, 48000, 1.01);
    auto out = in;
    Limiter limiter;
    limiter.prepare(48000);
    limiter.process(out.data(), out.size() / 2);
    const double pure = impurity(out, 440, 48000, 12000, 48000);
    check(pure < -50, "a tone just past full scale stays a pure tone (dB)", pure);
    auto bent = in;
    for (float &v : bent)
        if (std::abs(v) > 1) v = std::tanh(v);
    check(impurity(bent, 440, 48000, 12000, 48000) > -35, "  which the old way did not leave it (dB)",
          impurity(bent, 440, 48000, 12000, 48000));
}

void back() {
    // One peak, then quiet: the volume comes back all the way and the values are the same again.
    std::vector<float> in(48000 * 2 * 2, 0.25f);
    in[2000] = 1.9f;
    auto out = in;
    Limiter limiter;
    limiter.prepare(48000);
    limiter.process(out.data(), out.size() / 2);
    check(std::abs(out[2000 + 240 * 2] - Limiter::Ceiling) < 1e-4, "one high peak comes out at the ceiling", out[2000 + 480]);
    check(out.back() == 0.25f && limiter.gain() == 1.0, "two seconds later the volume is all back", limiter.gain());
    limiter.prepare(44100);
    std::vector<float> next(441 * 2 * 2, 0.5f);
    limiter.process(next.data(), next.size() / 2);
    check(next[0] == 0 && next.back() == 0.5f, "another output rate starts it anew", next.back());
}

} // namespace

int main() {
    rates();
    quiet();
    loud();
    barely();
    back();
    std::printf("%d checks, %d failed\n", checks, failures);
    return failures ? 1 : 0;
}
