// What the mining kit needs of the system (mining/kit_host.h) on Android:
// HTTP through HttpURLConnection (KitHttp.kt), a line's voice as AAC, which
// every Anki plays, through the system's encoder (VoiceEncoder.kt), and
// AnkiDroid on the same device (AnkiDroid.kt). All three are reached over JNI
// (android/app/src/main/cpp/jni_bridge.h). The game hands the voice over as a
// WAV file (the engine decodes whatever the game keeps it in,
// app/Sources/Native/fate_engine.mm).
#include "mining/kit_host.h"
#if ORE_MINING_KIT

#include <algorithm>
#include <cstdint>
#include <string>

#include "jni_bridge.h"

namespace ore {
namespace {

// A WAV file of 16-bit samples, as fate_engine.mm writes it: where its samples
// are, how many frames, the rate and the channels. False for anything else.
bool wav_samples(const std::string &file, size_t &at_samples, size_t &frames, int &rate, int &channels) {
	auto u16 = [&](size_t at) { return uint32_t(uint8_t(file[at])) | uint32_t(uint8_t(file[at + 1])) << 8; };
	auto u32 = [&](size_t at) { return u16(at) | u16(at + 2) << 16; };
	if (file.size() < 44 || file.compare(0, 4, "RIFF") != 0 || file.compare(8, 4, "WAVE") != 0) return false;
	size_t at = 12;
	bool known = false;
	while (at + 8 <= file.size()) {
		const size_t size = u32(at + 4);
		if (file.compare(at, 4, "fmt ") == 0 && size >= 16 && at + 24 <= file.size()) {
			if (u16(at + 8) != 1 || u16(at + 22) != 16) return false;
			channels = int(u16(at + 10));
			rate = int(u32(at + 12));
			known = channels >= 1 && channels <= 2 && rate > 0;
		} else if (file.compare(at, 4, "data") == 0) {
			if (!known) return false;
			const size_t bytes = std::min(size, file.size() - (at + 8));
			at_samples = at + 8;
			frames = bytes / (size_t(channels) * 2);
			return frames > 0;
		}
		at += 8 + size + (size & 1);
	}
	return false;
}

// Written as AAC in an MPEG-4 file by the system.
bool android_encode_voice(const std::string &file, const std::string &ending, std::string &out, std::string &type,
                          std::string &out_ending) {
	if (ending != "wav") return false;
	size_t at = 0, frames = 0;
	int rate = 0, channels = 0;
	if (!wav_samples(file, at, frames, rate, channels)) return false;
	// Android runs on little-endian machines only, so the samples are the bytes the encoder wants.
	std::string encoded = jni_encode_voice(file.substr(at, frames * size_t(channels) * 2), rate, channels);
	if (encoded.empty()) return false;
	out = std::move(encoded);
	type = "audio/mp4";
	out_ending = "m4a";
	return true;
}

}  // namespace

HttpFetch host_http_fetcher() {
	return jni_kit_fetch;
}

VoiceEncoder host_voice_encoder() {
	return android_encode_voice;
}

AnkiAppHost host_anki_app() {
	AnkiAppHost host;
	host.ankidroid = jni_ankidroid;
	return host;
}

}  // namespace ore

#endif  // ORE_MINING_KIT
