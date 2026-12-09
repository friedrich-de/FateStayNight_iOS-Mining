// The native side of the Kotlin class Native: the game's C interface (api/ore_api.h, over the
// engine) and the mining kit's (api/ore_kit.h) for the app, and putting the game's picture on
// the screen. The engine plays the game's sound itself.
#include <android/log.h>
#include <android/native_window.h>
#include <android/native_window_jni.h>
#include <jni.h>
#include <malloc.h>

#include <chrono>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <string>

#include "api/ore_api.h"
#include "api/ore_kit.h"
#include "jni_bridge.h"
#include "shiorikrkr.h"
#include "util/log.h"

namespace {

using ore::jni_bytes;
using ore::jni_string;

jmethodID g_on_dialog = nullptr;
jmethodID g_modal_frame = nullptr;

// One game: the engine, the surface its picture goes to, and the Kotlin object that shows
// its message boxes.
struct Session {
	OreEngine *engine = nullptr;
	jobject host = nullptr;  // global reference to the EngineHost
	// The surface comes and goes on the main thread while the engine's thread draws; the
	// engine is set and taken on the engine's thread and read on the main thread for an answer.
	std::mutex window_mu;
	ANativeWindow *window = nullptr;
	bool window_fresh = false;     // nothing was drawn into this surface yet
	int buffer_width = 0;          // the size the surface's buffers were given
	int buffer_height = 0;
	int picture_width = 800;       // the size of the game's picture: 800x600, 1280x960 with the
	int picture_height = 600;      // patch's high-resolution pictures
	uint64_t shown = 0;            // ore_frame_serial of the picture on the screen
	// How long the game's steps and its pictures take, told to the log every so often: the
	// engine draws on the processor here, and this is how a device shows whether it keeps up.
	int64_t step_ns = 0, step_max_ns = 0, draw_ns = 0, draw_max_ns = 0;
	int steps = 0, draws = 0;
};

int64_t now_ns() {
	return std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

const int kTimedSteps = 600;  // ten seconds of the game

Session *session_of(jlong handle) {
	return reinterpret_cast<Session *>(handle);
}

void log_to_logcat(ore::LogLevel level, const char *message) {
	static const int priority[] = {ANDROID_LOG_DEBUG, ANDROID_LOG_INFO, ANDROID_LOG_WARN, ANDROID_LOG_ERROR};
	__android_log_write(priority[int(level)], "FateStayNight", message);
}

// The game asks for a message box (on the engine's thread, which then waits for the answer).
void on_dialog(void *ctx, const char *utf8_text, int kind) {
	auto *s = static_cast<Session *>(ctx);
	JNIEnv *env = ore::jni_env();
	if (!env || !s->host) return;
	jbyteArray text = jni_bytes(env, utf8_text ? utf8_text : "");
	env->CallVoidMethod(s->host, g_on_dialog, text, jint(kind));
	ore::jni_failed(env, "onDialog");
	env->DeleteLocalRef(text);
}

// The game shows a modal window of its own (Window.showModal): the engine calls this over and
// over on the engine's thread, inside the game's frame, until the window closes. The screen runs
// one of its frames there (GameActivity.modalFrame). On the iPhone the run loop does the same.
void on_modal_pump(void *ctx) {
	auto *s = static_cast<Session *>(ctx);
	JNIEnv *env = ore::jni_env();
	if (!env || !s->host) return;
	env->CallVoidMethod(s->host, g_modal_frame);
	ore::jni_failed(env, "modalFrame");
}

// ---------------------------------------------------------------- the game's life

jlong new_session(JNIEnv *env, jclass, jobject host) {
	auto *s = new Session();
	s->host = env->NewGlobalRef(host);
	return reinterpret_cast<jlong>(s);
}

// Starts the game (on the engine's thread, which every later call but answerDialog comes from).
// paths: the game folder, the saves, the work folder, then the scripts and the font, each
// null when there is none (OreConfig's order). Null when it runs, otherwise the reason it does not.
jbyteArray boot(JNIEnv *env, jclass, jlong handle, jobjectArray paths, jint autosave_lines, jboolean resume, jboolean hd) {
	Session *s = session_of(handle);
	enum { DATA, SAVES, WORK, COMPAT, HOOK, TOUCH, FONT, AUTOSAVE, CHOICES, COUNT };
	std::string text[COUNT];
	bool given[COUNT] = {};
	for (int i = 0; i < COUNT && i < env->GetArrayLength(paths); ++i) {
		auto path = static_cast<jbyteArray>(env->GetObjectArrayElement(paths, i));
		if (!path) continue;
		text[i] = jni_string(env, path);
		given[i] = true;
		env->DeleteLocalRef(path);
	}
	auto named = [&](int i) { return given[i] ? text[i].c_str() : nullptr; };
	OreConfig config{};
	config.data_dir = named(DATA);
	config.save_dir = named(SAVES);
	config.work_dir = named(WORK);
	config.compat_path = named(COMPAT);
	config.hook_path = named(HOOK);
	config.touch_path = named(TOUCH);
	config.font_path = named(FONT);
	config.autosave_path = named(AUTOSAVE);
	config.autosave_lines = autosave_lines;
	config.resume = resume ? 1 : 0;
	config.choices_path = named(CHOICES);
	config.hd = hd ? 1 : 0;
	char error[1024] = "";
	OreEngine *engine = ore_create(&config, error, int(sizeof error));
	if (!engine) return jni_bytes(env, error[0] ? error : "The game could not be started.");
	ore_set_ui_callbacks(engine, s, on_dialog);
	shiorikrkr_set_modal_pump(on_modal_pump, s);
	std::lock_guard<std::mutex> lock(s->window_mu);
	s->engine = engine;
	s->window_fresh = true;
	return nullptr;
}

// For checks (ore_probe): a driver script from this folder runs in the game after the app's own.
jboolean probe(JNIEnv *env, jclass, jlong handle, jbyteArray folder) {
	Session *s = session_of(handle);
	return s->engine && ore_probe(s->engine, jni_string(env, folder).c_str()) == 1 ? JNI_TRUE : JNI_FALSE;
}

void destroy(JNIEnv *env, jclass, jlong handle) {
	Session *s = session_of(handle);
	{
		std::lock_guard<std::mutex> lock(s->window_mu);
		if (s->window) ANativeWindow_release(s->window);
		s->window = nullptr;
	}
	if (OreEngine *engine = s->engine) {
		ore_set_kit(engine, nullptr);
		shiorikrkr_set_modal_pump(nullptr, nullptr);
		// Saves the reader's place when the auto save is on. A save that fails asks with a
		// message box, whose answer (answer_dialog) must still find the engine: it is taken
		// away only once the game has ended.
		ore_destroy(engine);
		// What the game has freed goes back to the system now, not when the allocator sees
		// fit; the launcher that follows needs little. (Android 9 and later; before, the
		// call does nothing.) The line says what the game has not freed.
		mallopt(M_PURGE, 0);
		log_info("the game has ended: %zu MB are still held by the app's native side", size_t(mallinfo().uordblks) >> 20);
		std::lock_guard<std::mutex> lock(s->window_mu);
		s->engine = nullptr;
	}
	if (s->host) env->DeleteGlobalRef(s->host);
	delete s;
}

// The screen is closing while the game waits in a modal window of its own: asks the game to
// end, which is what gets its thread out of that window (the engine's thread, inside a frame).
void request_quit(JNIEnv *, jclass, jlong handle) {
	Session *s = session_of(handle);
	if (!s->engine) return;
	char out[256] = "";
	if (shiorikrkr_eval("System.exit()", out, uint32_t(sizeof out)) != 0) log_warn("ending the game: %s", out);
}

jint frame(JNIEnv *, jclass, jlong handle) {
	Session *s = session_of(handle);
	if (!s->engine) return 0;
	const int64_t began = now_ns();
	const jint result = ore_frame(s->engine, 0);
	const int64_t took = now_ns() - began;
	s->step_ns += took;
	if (took > s->step_max_ns) s->step_max_ns = took;
	if (++s->steps >= kTimedSteps) {
		char line[200];
		snprintf(line, sizeof line, "%d steps: %.1f ms each, %.1f ms the longest; %d pictures of %dx%d: %.1f ms each, %.1f ms the longest",
		         s->steps, double(s->step_ns) / s->steps / 1e6, double(s->step_max_ns) / 1e6, s->draws, s->picture_width,
		         s->picture_height, s->draws ? double(s->draw_ns) / s->draws / 1e6 : 0.0, double(s->draw_max_ns) / 1e6);
		__android_log_write(ANDROID_LOG_INFO, "FateStayNight", line);
		s->step_ns = s->step_max_ns = s->draw_ns = s->draw_max_ns = 0;
		s->steps = s->draws = 0;
	}
	return result;
}

jbyteArray last_error(JNIEnv *env, jclass, jlong handle) {
	Session *s = session_of(handle);
	return jni_bytes(env, s->engine ? ore_last_error(s->engine) : "");
}

// The app left the screen or came back. Leaving saves the reader's place (the auto save).
void set_paused(JNIEnv *, jclass, jlong handle, jboolean paused) {
	Session *s = session_of(handle);
	if (!s->engine) return;
	// The process goes on while the app is away: the game's sound stops with it, before the
	// save, which can take a moment.
	if (paused) shiorikrkr_suspend_audio(1);
	ore_set_paused(s->engine, paused ? 1 : 0);
	if (!paused) shiorikrkr_suspend_audio(0);
}

// The game's sound off at once as the app leaves the screen, from the main thread: the engine's
// thread may be waiting for a message box's answer and come to set_paused only later.
void silence(JNIEnv *, jclass) {
	shiorikrkr_suspend_audio(1);
}

// ---------------------------------------------------------------- the picture

void set_geometry_locked(Session *s) {
	if (!s->window) return;
	// The buffers keep the picture's own size; the system scales them to the view.
	ANativeWindow_setBuffersGeometry(s->window, s->picture_width, s->picture_height, WINDOW_FORMAT_RGBX_8888);
	s->buffer_width = s->picture_width;
	s->buffer_height = s->picture_height;
	s->window_fresh = true;
}

// The surface of the game's view, or null when it is gone (main thread).
void set_surface(JNIEnv *env, jclass, jlong handle, jobject surface) {
	Session *s = session_of(handle);
	std::lock_guard<std::mutex> lock(s->window_mu);
	if (s->window) ANativeWindow_release(s->window);
	s->window = surface ? ANativeWindow_fromSurface(env, surface) : nullptr;
	s->window_fresh = true;
	set_geometry_locked(s);
}

// Draws the engine's picture when it changed since the last call. The engine holds it as B, G,
// R, A bytes; the surface wants R, G, B, X. Returns the picture's size, width << 16 | height,
// which the screen needs to place a finger: 800x600, or 1280x960 with the patch's
// high-resolution pictures. 0 before the first picture.
jint present(JNIEnv *, jclass, jlong handle) {
	Session *s = session_of(handle);
	std::lock_guard<std::mutex> lock(s->window_mu);
	if (!s->engine) return 0;
	int width = 0, height = 0;
	const uint8_t *pixels = ore_framebuffer(s->engine, &width, &height);
	if (!pixels || width <= 0 || height <= 0 || width > 0x7fff || height > 0xffff) return 0;
	const jint size = jint(width) << 16 | jint(height);
	if (width != s->picture_width || height != s->picture_height) {
		s->picture_width = width;
		s->picture_height = height;
		set_geometry_locked(s);
	}
	if (!s->window) return size;
	uint64_t serial = ore_frame_serial(s->engine);
	if (!s->window_fresh && serial == s->shown) return size;
	const int64_t began = now_ns();
	ANativeWindow_Buffer buffer;
	if (ANativeWindow_lock(s->window, &buffer, nullptr) != 0) return size;
	int rows = height < buffer.height ? height : buffer.height;
	int columns = width < buffer.width ? width : buffer.width;
	for (int y = 0; y < rows; ++y) {
		uint32_t *to = reinterpret_cast<uint32_t *>(static_cast<uint8_t *>(buffer.bits) + size_t(y) * size_t(buffer.stride) * 4);
		const uint8_t *row = pixels + size_t(y) * size_t(width) * 4;
		for (int x = 0; x < columns; ++x) {
			uint32_t bgra;
			memcpy(&bgra, row + size_t(x) * 4, 4);
			to[x] = 0xFF000000u | (bgra & 0x0000FF00u) | (bgra >> 16 & 0xFFu) | (bgra & 0xFFu) << 16;
		}
	}
	ANativeWindow_unlockAndPost(s->window);
	s->window_fresh = false;
	s->shown = serial;
	const int64_t took = now_ns() - began;
	s->draw_ns += took;
	if (took > s->draw_max_ns) s->draw_max_ns = took;
	++s->draws;
	return size;
}

// ---------------------------------------------------------------- input and answers

void mouse_move(JNIEnv *, jclass, jlong handle, jint x, jint y) {
	if (Session *s = session_of(handle); s->engine) ore_mouse_move(s->engine, x, y);
}

void mouse_button(JNIEnv *, jclass, jlong handle, jint button, jboolean down) {
	if (Session *s = session_of(handle); s->engine) ore_mouse_button(s->engine, button, down ? 1 : 0);
}

void mouse_wheel(JNIEnv *, jclass, jlong handle, jint delta) {
	if (Session *s = session_of(handle); s->engine) ore_mouse_wheel(s->engine, delta);
}

// Whether a finger at a place of the picture is on one of the game's sliders (ore_touch_knob).
// knob: where to press the mouse, x and y, and 1 when the knob goes up and down.
jboolean touch_knob(JNIEnv *env, jclass, jlong handle, jint x, jint y, jintArray knob) {
	Session *s = session_of(handle);
	int press_x = 0, press_y = 0, vertical = 0;
	if (!s->engine || ore_touch_knob(s->engine, x, y, &press_x, &press_y, &vertical) != 1) return JNI_FALSE;
	const jint found[3] = {press_x, press_y, vertical};
	env->SetIntArrayRegion(knob, 0, 3, found);
	return JNI_TRUE;
}

void key(JNIEnv *, jclass, jlong handle, jint vk, jboolean down) {
	if (Session *s = session_of(handle); s->engine) ore_key(s->engine, vk, down ? 1 : 0);
}

// The answer to a message box, from the main thread: the engine's thread waits for it inside a frame.
void answer_dialog(JNIEnv *, jclass, jlong handle, jint result) {
	Session *s = session_of(handle);
	std::lock_guard<std::mutex> lock(s->window_mu);
	if (s->engine) ore_answer_dialog(s->engine, result);
}

// ---------------------------------------------------------------- mining in the game (api/ore_kit.h)

OreKit *kit_of(jlong handle) {
	return reinterpret_cast<OreKit *>(handle);
}

void on_kit_event(void *, const char *name, const char *payload_json) {
	ore::jni_kit_event(name, payload_json);
}

// Opens the app's one mining kit, which stays for as long as the app runs. 0
// with the reason in error[0] when it cannot be opened.
jlong kit_open(JNIEnv *env, jclass, jbyteArray folder, jbyteArray resources, jobjectArray error) {
	std::string where = jni_string(env, folder), files = jni_string(env, resources);
	char problem[512] = "";
	OreKit *kit = ore_kit_open(where.c_str(), files.c_str(), problem, int(sizeof problem));
	if (!kit) {
		jbyteArray text = jni_bytes(env, problem[0] ? problem : "Mining in the game could not be started.");
		env->SetObjectArrayElement(error, 0, text);
		return 0;
	}
	ore_kit_set_events(kit, nullptr, on_kit_event);
	return reinterpret_cast<jlong>(kit);
}

// The kit's answer to a method as JSON. Waits for the answer, which may come from the network.
jbyteArray kit_call(JNIEnv *env, jclass, jlong kit, jbyteArray method, jbyteArray params) {
	std::string name = jni_string(env, method), json = jni_string(env, params);
	char *answer = ore_kit_call(kit_of(kit), name.c_str(), json.c_str());
	jbyteArray out = jni_bytes(env, answer ? answer : R"({"ok":false,"error":"The kit did not answer.","kind":"internal"})");
	ore_kit_free(answer);
	return out;
}

// A file of the kit's for the popup's page, with its media type in type[0]. Null when there is none.
jbyteArray kit_data(JNIEnv *env, jclass, jlong kit, jbyteArray method, jbyteArray params, jobjectArray type) {
	std::string name = jni_string(env, method), json = jni_string(env, params);
	uint8_t *bytes = nullptr;
	int64_t length = 0;
	char media[128] = "";
	if (!ore_kit_data(kit_of(kit), name.c_str(), json.c_str(), &bytes, &length, media, int(sizeof media)) || !bytes) return nullptr;
	jbyteArray out = env->NewByteArray(jsize(length));
	if (out && length > 0) env->SetByteArrayRegion(out, 0, jsize(length), reinterpret_cast<const jbyte *>(bytes));
	ore_kit_free(bytes);
	jbyteArray text = jni_bytes(env, media);
	env->SetObjectArrayElement(type, 0, text);
	return out;
}

jboolean kit_direct(JNIEnv *, jclass, jlong kit) {
	return kit && ore_kit_direct(kit_of(kit)) ? JNI_TRUE : JNI_FALSE;
}

// Gives the game the kit, or takes it away with 0 (the engine's thread).
void set_kit(JNIEnv *, jclass, jlong handle, jlong kit) {
	if (Session *s = session_of(handle); s->engine) ore_set_kit(s->engine, kit_of(kit));
}

// What a tap at a place of the game's picture is (ore_text_tap), into what[0]:
// 0 the game's, 1 a word of the text, 2 the text box beside the words. For a
// word the answer is the JSON the popup's page takes.
jbyteArray text_tap(JNIEnv *env, jclass, jlong handle, jint x, jint y, jintArray what) {
	Session *s = session_of(handle);
	char *json = nullptr;
	jint kind = s->engine ? ore_text_tap(s->engine, x, y, &json) : 0;
	env->SetIntArrayRegion(what, 0, 1, &kind);
	jbyteArray out = json ? jni_bytes(env, json) : nullptr;
	ore_kit_free(json);
	return out;
}

void set_reading_hold(JNIEnv *, jclass, jlong handle, jboolean hold) {
	if (Session *s = session_of(handle); s->engine) ore_set_reading_hold(s->engine, hold ? 1 : 0);
}

// A request of the kit's is under way in Kotlin (KitHttp.kt): tells how far it is, and hears whether to go on.
jboolean fetch_step(JNIEnv *, jclass, jlong handle, jlong taken, jlong expected) {
	return ore::jni_fetch_step(handle, taken, expected) ? JNI_TRUE : JNI_FALSE;
}

const JNINativeMethod kMethods[] = {
    {"newSession", "(Lio/github/friedrich_de/fatestaynight/EngineHost;)J", reinterpret_cast<void *>(new_session)},
    {"boot", "(J[[BIZZ)[B", reinterpret_cast<void *>(boot)},
    {"probe", "(J[B)Z", reinterpret_cast<void *>(probe)},
    {"destroy", "(J)V", reinterpret_cast<void *>(destroy)},
    {"frame", "(J)I", reinterpret_cast<void *>(frame)},
    {"lastError", "(J)[B", reinterpret_cast<void *>(last_error)},
    {"setPaused", "(JZ)V", reinterpret_cast<void *>(set_paused)},
    {"silence", "()V", reinterpret_cast<void *>(silence)},
    {"requestQuit", "(J)V", reinterpret_cast<void *>(request_quit)},
    {"setSurface", "(JLandroid/view/Surface;)V", reinterpret_cast<void *>(set_surface)},
    {"present", "(J)I", reinterpret_cast<void *>(present)},
    {"mouseMove", "(JII)V", reinterpret_cast<void *>(mouse_move)},
    {"mouseButton", "(JIZ)V", reinterpret_cast<void *>(mouse_button)},
    {"mouseWheel", "(JI)V", reinterpret_cast<void *>(mouse_wheel)},
    {"touchKnob", "(JII[I)Z", reinterpret_cast<void *>(touch_knob)},
    {"key", "(JIZ)V", reinterpret_cast<void *>(key)},
    {"answerDialog", "(JI)V", reinterpret_cast<void *>(answer_dialog)},
    {"kitOpen", "([B[B[[B)J", reinterpret_cast<void *>(kit_open)},
    {"kitCall", "(J[B[B)[B", reinterpret_cast<void *>(kit_call)},
    {"kitData", "(J[B[B[[B)[B", reinterpret_cast<void *>(kit_data)},
    {"kitDirect", "(J)Z", reinterpret_cast<void *>(kit_direct)},
    {"setKit", "(JJ)V", reinterpret_cast<void *>(set_kit)},
    {"textTap", "(JII[I)[B", reinterpret_cast<void *>(text_tap)},
    {"setReadingHold", "(JZ)V", reinterpret_cast<void *>(set_reading_hold)},
    {"fetchStep", "(JJJ)Z", reinterpret_cast<void *>(fetch_step)},
};

}  // namespace

extern "C" JNIEXPORT jint JNI_OnLoad(JavaVM *vm, void *) {
	JNIEnv *env = nullptr;
	if (vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6) != JNI_OK) return JNI_ERR;
	ore::set_log_sink(log_to_logcat);
	if (!ore::jni_bridge_init(vm, env)) return JNI_ERR;
	jclass native = env->FindClass(ore::kNativeClass);
	jclass host = env->FindClass(ore::kHostClass);
	if (!native || !host) return JNI_ERR;
	g_on_dialog = env->GetMethodID(host, "onDialog", "([BI)V");
	g_modal_frame = env->GetMethodID(host, "modalFrame", "()V");
	if (!g_on_dialog || !g_modal_frame) return JNI_ERR;
	if (env->RegisterNatives(native, kMethods, jint(sizeof kMethods / sizeof kMethods[0])) != JNI_OK) return JNI_ERR;
	return JNI_VERSION_1_6;
}
