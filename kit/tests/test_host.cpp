// The host of the kit's own checks (mining/kit_host.h): no network, no encoder
// and no Anki app beside it. The checks make up what they need themselves.
#include "mining/kit_host.h"
#if ORE_MINING_KIT

namespace ore {

HttpFetch host_http_fetcher() {
	return nullptr;
}

VoiceEncoder host_voice_encoder() {
	return nullptr;
}

AnkiAppHost host_anki_app() {
	return AnkiAppHost();
}

}  // namespace ore

#endif  // ORE_MINING_KIT
