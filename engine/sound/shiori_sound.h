/* This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
 * If a copy of the MPL was not distributed with this file, You can obtain one at
 * https://mozilla.org/MPL/2.0/. */

// The arithmetic of the engine's sound output: how a sound is brought to the output's sample
// rate, and how the sum of all sounds is kept below the loudest value the output can carry.
// Plain C++, without the engine or a system's sound interface, so that sound_test.cpp can
// check it anywhere. engine/build.sh copies this file beside KiriKit's shiori_audio.mm, whose
// mixer uses it.
#pragma once

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstring>
#include <vector>

namespace shiori::sound {

// The values between two samples of a sound, for one step (source frames an output frame).
//
// A straight line from one sample to the next, which KiriKit draws, adds tones above the
// sound's own range that were never recorded and dulls the ones below: with a voice of 22,050
// Hz on an output of 48,000 Hz it can be heard. This is the usual better way: every value is
// worked out from the 48 samples before it and the 48 after it (a sinc under a Kaiser window),
// which keeps what the sound holds and lets nothing through that is above its range.
class Kernel {
public:
    static constexpr int Half = 48;       // source frames on each side
    static constexpr int Taps = 2 * Half;
    static constexpr int Phases = 256;    // places between two source frames; in between, a line

    explicit Kernel(double step) : Step(step), Rows(size_t(Phases + 1) * Taps) {
        const double pi = 3.14159265358979323846;
        // Half the lower of the two rates, less half the filter's slope (0.0457 of the
        // source's rate for this length and window), so that the slope ends there.
        const double cutoff = 0.5 / std::max(step, 1.0) - 0.0229;
        const double beta = 6.76; // 70 dB
        const double whole = bessel(beta);
        for (int p = 0; p <= Phases; ++p) {
            float *row = &Rows[size_t(p) * Taps];
            double sum = 0, values[Taps];
            for (int j = 0; j < Taps; ++j) {
                const double x = double(j - (Half - 1)) - double(p) / Phases; // from the place asked for
                const double edge = x / Half;
                const double window = std::abs(edge) < 1 ? bessel(beta * std::sqrt(1 - edge * edge)) / whole : 0;
                const double angle = 2 * pi * cutoff * x;
                values[j] = (std::abs(angle) < 1e-9 ? 1.0 : std::sin(angle) / angle) * window;
                sum += values[j];
            }
            for (int j = 0; j < Taps; ++j) row[j] = float(values[j] / sum);
        }
    }

    double step() const { return Step; }

    // The value `fraction` (0 to 1) after a source frame, from interleaved stereo. `first` is
    // the frame Half - 1 before that one; Taps frames are read from there.
    void at(const float *first, double fraction, float &left, float &right) const {
        const double place = fraction * Phases;
        const int p = std::min(int(place), Phases - 1);
        const float t = float(place - p);
        const float *a = &Rows[size_t(p) * Taps], *b = a + Taps;
        float l = 0, r = 0;
        {
#ifdef __clang__
#pragma clang fp reassociate(on) contract(fast)
#endif
            for (int j = 0; j < Taps; ++j) {
                const float c = a[j] + t * (b[j] - a[j]);
                l += c * first[j * 2];
                r += c * first[j * 2 + 1];
            }
        }
        left = l;
        right = r;
    }

private:
    // The modified Bessel function of the first kind, order 0.
    static double bessel(double x) {
        double sum = 1, term = 1;
        for (int k = 1; k < 40; ++k) {
            term *= (x / (2 * k)) * (x / (2 * k));
            sum += term;
        }
        return sum;
    }

    double Step;
    std::vector<float> Rows;
};

// The kernels of the rates in use (a handful in a game), made when first asked for.
class Kernels {
public:
    const Kernel &of(double step) {
        for (const Kernel &k : All)
            if (k.step() == step) return k;
        if (All.size() >= 16) All.clear();
        All.emplace_back(step);
        return All.back();
    }

private:
    std::vector<Kernel> All;
};

// Keeps the mix below full scale. The game's voices are recorded up to nine tenths of it and
// more, so a voice over music goes past it all the time.
//
// The mix is held back for five milliseconds. Where a peak past the ceiling is coming, the
// volume of everything goes down over those five milliseconds, just as far as that peak
// needs, and comes back after it, so no wave is cut or bent. A mix that stays below the
// ceiling comes out as it went in, value for value.
class Limiter {
public:
    static constexpr float Ceiling = 0.97f; // a little room: the wave between two samples can be higher
    static constexpr double Ahead = 0.005;  // seconds
    static constexpr double Back = 0.080;   // seconds in which two thirds of the volume are back

    // For an output of this many frames a second. Starts anew when that changes.
    void prepare(double rate) {
        if (rate == Rate) return;
        Rate = rate;
        Length = std::max(1, int(rate * Ahead + 0.5));
        Rise = std::exp(-1.0 / (rate * Back));
        reset();
    }

    void reset() {
        if (Rate <= 0) return;
        Held.assign(size_t(Length) * 2, 0.0f);
        Gains.assign(size_t(Length), 1.0);
        Lows.assign(size_t(Length) + 1, Low{});
        At = 0;
        Now = 0;
        First = Count = 0;
        Gain = 1;
        Sum = Length;
        Lowered = 0;
    }

    int delay() const { return Length; }
    // The volume the last frame went out with (1: untouched).
    double gain() const { return Lowered ? std::min(1.0, Sum / Length) : 1.0; }

    // Interleaved stereo, in place; what comes out is `delay()` frames behind what goes in.
    void process(float *frames, size_t count) {
        for (size_t i = 0; i < count; ++i, frames += 2) {
            const float peak = std::max(std::abs(frames[0]), std::abs(frames[1]));
            const double need = peak > Ceiling ? double(Ceiling) / peak : 1.0;

            // The lowest volume any of the frames held back asks for, this one with them.
            const int size = Length + 1;
            while (Count > 0 && Lows[size_t((First + Count - 1) % size)].need >= need) --Count;
            if (Count > 0 && Now - Lows[size_t(First)].at > (unsigned long long)Length) {
                First = (First + 1) % size;
                --Count;
            }
            Lows[size_t((First + Count) % size)] = Low{Now, need};
            ++Count;
            ++Now;

            // Down at once, back slowly; and the mean over the frames held back makes the way
            // down a slope that has arrived when the peak goes out.
            Gain = std::min(Lows[size_t(First)].need, 1.0 - (1.0 - Gain) * Rise);
            if (Gain > 0.9999) Gain = 1.0;
            double &oldest = Gains[size_t(At)];
            Lowered += int(Gain != 1.0) - int(oldest != 1.0);
            Sum += Gain - oldest;
            oldest = Gain;
            if (!Lowered) Sum = Length;

            float *held = &Held[size_t(At) * 2];
            const float left = held[0], right = held[1];
            held[0] = frames[0];
            held[1] = frames[1];
            At = At + 1 == Length ? 0 : At + 1;
            if (Lowered) {
                const float volume = float(Sum / Length);
                frames[0] = std::clamp(left * volume, -1.0f, 1.0f);
                frames[1] = std::clamp(right * volume, -1.0f, 1.0f);
            } else {
                frames[0] = left;
                frames[1] = right;
            }
        }
    }

private:
    struct Low {
        unsigned long long at = 0;
        double need = 1;
    };

    double Rate = 0, Rise = 0;
    int Length = 0;
    std::vector<float> Held;   // the frames held back, a ring
    std::vector<double> Gains; // the volumes of as many frames, a ring in step with it
    std::vector<Low> Lows;     // what the frames held back ask for: only ever rising, a ring
    int At = 0, First = 0, Count = 0, Lowered = 0;
    unsigned long long Now = 0;
    double Gain = 1, Sum = 0;
};

} // namespace shiori::sound
