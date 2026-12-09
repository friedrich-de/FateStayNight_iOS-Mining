// The game for the app (api/ore_api.h) and the three functions of the mining
// kit that need the game (api/ore_kit.h), over KiriKit's engine (shiorikrkr.h).
//
// The engine runs the game's own scripts; the mining hook (hook/fate_mining.tjs)
// is a script beside them that knows the page as it stands. This file lays the
// game folder out for the engine, runs the frames, carries input and the
// picture, and answers what a tap on the text is by asking the hook.
//
// Android compiles this file as plain C++ (android/app/src/main/cpp/CMakeLists.txt):
// what needs Apple's system has a version of its own there, below __APPLE__.
#ifdef __APPLE__
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#else
#include <atomic>
#include <chrono>
#include <filesystem>
#include <system_error>
#include <thread>
#endif

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <string>
#include <vector>

#include <sys/stat.h>

#include "api/ore_api.h"
#include "api/ore_kit_internal.h"
#include "mining/anki_app.h"
#include "mining/mining.h"
#include "save_keep.h"
#include "shiorikrkr.h"
#include "util/json.h"
#include "util/log.h"
#if defined(__ANDROID__)
#include <android/log.h>
#endif

struct OreEngine {
	std::string error;
	bool started = false, quit = false, paused = false, hold = false;

	// The scripts run beside the game's own (hook/): their names in the work folder, and
	// whether they ran. What the patch's scripts miss on this engine, the mining hook, and the
	// one that knows the game's sliders for a finger.
	std::string compat_name, hook_name, touch_name;
	bool hooked = false;
	int hook_tries = 0;

	// Auto save and continue (hook/fate_autosave.tjs, docs/AUTOSAVE.md): the script's name in
	// the work folder, how many lines lie between two saves (0: off), whether this start is
	// still to go on from the save, and for how many frames that has been asked.
	std::string auto_name;
	int auto_lines = 0;
	bool auto_on = false, resume = false, resuming = false;
	int resume_tries = 0;

	// The copy kept beside the auto save (save_keep.h, docs/AUTOSAVE.md): the save's file and
	// the copy's, the save as it was when the copy was made of it, when that was looked at
	// last, and whether this start has gone back to the copy already.
	std::string auto_file, auto_kept;
	ore::FileStamp kept_of;
	std::chrono::steady_clock::time_point kept_looked{};
	bool kept_used = false;

	// The save at every choice (hook/fate_choices.tjs): the script's name in the work folder,
	// and whether it is still to tie itself to the game's objects, which the game makes while
	// it starts.
	std::string choices_name;
	bool choices_waiting = false;
	int choices_tries = 0;

	// Whether the game runs with the patch's high-resolution pictures (patch_hd.xp3 was given).
	bool hd = false;

	// The picture of the last frame, as the app takes it.
	const uint8_t *pixels = nullptr;
	std::vector<uint8_t> converted;
	int width = 0, height = 0;
	uint64_t serial = 0;

	int mouse_x = 0, mouse_y = 0;

	// A message box that waits for its answer.
	void *ui_ctx = nullptr;
	OreDialogCallback dialog = nullptr;
#ifdef __APPLE__
	bool asking = false;
	int answer = 1;
#else
	// The engine's thread waits for the answer, which the app gives on a thread of its own.
	std::atomic<bool> asking{false};
	std::atomic<int> answer{1};
#endif

	// Mining: the kit, and the line it holds for the popup.
	OreKit *kit = nullptr;
	std::string captured;
	int64_t captured_id = 0;

	// The engine's last lines, for a failure that has to be told.
	std::deque<std::string> log;

	// A check's driver (ore_probe, tools/sweep): the folder the game is laid out in, the
	// driver's name there, what is evaluated before it, and the folder its pictures go to. A
	// picture the driver asked for is written a few frames later, when the game has drawn it.
	std::string work_dir;
	bool probing = false;
	std::string probe_name, probe_before, probe_out, shot_name;
	int shot_wait = 0;
};

namespace {

// The engine keeps one game a process; so does this.
OreEngine *running = nullptr;

void say(char *err, int err_len, const std::string &text) {
	if (!err || err_len <= 0) return;
	strncpy(err, text.c_str(), size_t(err_len) - 1);
	err[err_len - 1] = 0;
}

// A line of the game's log while a check's driver runs. "PROBE-SHOT <name>" asks for the
// picture as it stands a few frames from now (the driver holds the game still that long);
// the driver's other lines go to the app's log, where the check reads them.
void probe_line(OreEngine &e, const char *line) {
	if (const char *shot = strstr(line, "PROBE-SHOT ")) {
		std::string name;
		for (const char *c = shot + 11; *c; ++c) {
			const bool plain = (*c >= '0' && *c <= '9') || (*c >= 'a' && *c <= 'z') || (*c >= 'A' && *c <= 'Z') || *c == '-' || *c == '_';
			if (!plain) break;
			name.push_back(*c);
		}
		if (!name.empty() && name.size() < 64) {
			e.shot_name = name;
			e.shot_wait = 4;
		}
	} else if (strstr(line, "SWEEP-") || strstr(line, "PROBE-")) {
		log_info("probe: %s", line);
	}
}

void engine_log(void *context, const char *line) {
	OreEngine *e = static_cast<OreEngine *>(context);
	if (!e || !line) return;
	e->log.emplace_back(line);
	if (e->log.size() > 40) e->log.pop_front();
	if (e->probing) probe_line(*e, line);
#if defined(__ANDROID__)
	// Android's log is the one place a device's run can be read from afterwards (adb logcat):
	// all of a game's start, and after that the engine's own lines. The game's scripts write
	// lines of their own at every page, which are theirs to keep.
	if (!e->started || strncmp(line, "ShioriKrkr", 10) == 0) __android_log_write(ANDROID_LOG_DEBUG, "FateStayNightEngine", line);
#elif DEBUG
	fprintf(stderr, "krkr: %s\n", line);
#endif
}

// A message box of the game. The engine waits inside its frame for the answer,
// so the main thread's run loop is turned here until the app has given one.
int32_t engine_message(void *context, const char *text, const char *caption, const char *const *, int32_t count) {
	OreEngine *e = static_cast<OreEngine *>(context);
	std::string message = text ? text : "";
	// On one line: a log ends a line where the text has a new one, and whoever reads the log
	// for this message would see its first line alone.
	std::string logged;
	for (char c : message) {
		if (c == '\n') logged += " / ";
		else if (c != '\r') logged += c;
	}
	log_info("game message [%s]: %s", caption ? caption : "", logged.c_str());
	if (!e) return 0;
	// A check's driver has nobody to answer: the line above is what the check reads.
	if (e->probing) return 0;
	if (!e->dialog) {
		// Before the app listens (the game's start): kept, so a failed start can say why.
		e->error = message;
		return 0;
	}
	e->asking = true;
	e->answer = 1;
	e->dialog(e->ui_ctx, message.c_str(), count >= 2 ? 1 : 0);
#ifdef __APPLE__
	while (e->asking) CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, true);
#else
	// The engine runs on a thread of its own; the app shows the message box on its main
	// thread and answers there (ore_answer_dialog). This thread waits for that.
	while (e->asking) std::this_thread::sleep_for(std::chrono::milliseconds(20));
#endif
	// The buttons are OK alone, or Yes and No in this order.
	return count >= 2 && e->answer == 0 ? 1 : 0;
}

bool ends_with(const std::string &text, const char *ending) {
	size_t n = strlen(ending);
	return text.size() >= n && text.compare(text.size() - n, n, ending) == 0;
}

bool starts_with(const std::string &text, const char *start) {
	return text.compare(0, strlen(start), start) == 0;
}

// Which of the game folder's files the engine is given. The Japanese game is
// in eleven archives; of the patch's optional ones the two English ones are
// left out (this is the Japanese game), and so are the newer opening films,
// which this engine cannot show yet. Of the high-resolution pictures the
// first set (patch_hd.xp3, 1280x960) is given when the player wants it; the
// larger sets are left out.
bool wanted(const std::string &lower, bool hd) {
	if (!ends_with(lower, ".xp3")) return false;
	if (starts_with(lower, "patch_lang_")) return false;
	if (starts_with(lower, "patch_hd")) return hd && lower == "patch_hd.xp3";
	if (lower == "patch_op.xp3") return false;
	return true;
}

// Lays the game out in the work folder: a link to each archive, the saves as
// "savedata", the hook's script, and a font for text without one.
#ifdef __APPLE__
bool lay_out(const OreConfig &config, OreEngine &e, std::string &problem) {
	@autoreleasepool {
		NSFileManager *fm = NSFileManager.defaultManager;
		NSString *data = [NSString stringWithUTF8String:config.data_dir];
		NSString *work = [NSString stringWithUTF8String:config.work_dir];
		NSString *saves = [NSString stringWithUTF8String:config.save_dir];
		if (!data || !work || !saves) {
			problem = "The game's folders have no names.";
			return false;
		}
		[fm removeItemAtPath:work error:nil];
		NSError *error = nil;
		if (![fm createDirectoryAtPath:work withIntermediateDirectories:YES attributes:nil error:&error]) {
			problem = error.localizedDescription.UTF8String ?: "The work folder cannot be made.";
			return false;
		}
		[fm createDirectoryAtPath:saves withIntermediateDirectories:YES attributes:nil error:nil];
		int archives = 0;
		for (NSString *name in [fm contentsOfDirectoryAtPath:data error:nil]) {
			NSString *lower = name.lowercaseString;
			if (!wanted(lower.UTF8String, config.hd != 0)) continue;
			if ([fm createSymbolicLinkAtPath:[work stringByAppendingPathComponent:lower]
			             withDestinationPath:[data stringByAppendingPathComponent:name]
			                           error:nil]) {
				++archives;
				if ([lower isEqualToString:@"patch_hd.xp3"]) e.hd = true;
			}
		}
		if (archives == 0 || ![fm fileExistsAtPath:[work stringByAppendingPathComponent:@"data.xp3"]]) {
			problem = "There is no data.xp3 in the game folder.";
			return false;
		}
		[fm createSymbolicLinkAtPath:[work stringByAppendingPathComponent:@"savedata"] withDestinationPath:saves error:nil];
		auto script = [&](const char *path, std::string &name) {
			if (!path || !*path) return;
			NSString *file = [NSString stringWithUTF8String:path];
			if (file && [fm copyItemAtPath:file toPath:[work stringByAppendingPathComponent:file.lastPathComponent] error:nil])
				name = file.lastPathComponent.UTF8String;
		};
		script(config.compat_path, e.compat_name);
		script(config.hook_path, e.hook_name);
		script(config.touch_path, e.touch_name);
		script(config.autosave_path, e.auto_name);
		script(config.choices_path, e.choices_name);
		if (config.font_path && *config.font_path) {
			NSString *font = [NSString stringWithUTF8String:config.font_path];
			if (font) [fm createSymbolicLinkAtPath:[work stringByAppendingPathComponent:@"default.ttf"] withDestinationPath:font error:nil];
		}
		return true;
	}
}
#else
// The same with the C++ library's file system (Android). The work folder has to be on a file
// system that takes links: the app's own folder, not the shared storage the game folder may be on.
bool lay_out(const OreConfig &config, OreEngine &e, std::string &problem) {
	namespace fs = std::filesystem;
	if (!*config.data_dir || !*config.work_dir || !*config.save_dir) {
		problem = "The game's folders have no names.";
		return false;
	}
	const fs::path data(config.data_dir), work(config.work_dir), saves(config.save_dir);
	std::error_code error, ignored;
	// A link is removed, not what it points to: the game's archives and the saves stay.
	fs::remove_all(work, ignored);
	fs::create_directories(work, error);
	if (error || !fs::is_directory(work, ignored)) {
		problem = error ? error.message() : std::string();
		if (problem.empty()) problem = "The work folder cannot be made.";
		return false;
	}
	fs::create_directories(saves, ignored);
	int archives = 0;
	fs::directory_iterator entry(data, ignored), end;
	for (; entry != end; entry.increment(ignored)) {
		const std::string name = entry->path().filename().string();
		std::string lower = name;
		for (char &c : lower)
			if (c >= 'A' && c <= 'Z') c = char(c - 'A' + 'a');
		if (!wanted(lower, config.hd != 0)) continue;
		fs::create_symlink(data / name, work / lower, error);
		if (!error) {
			++archives;
			if (lower == "patch_hd.xp3") e.hd = true;
		}
	}
	if (archives == 0 || !fs::exists(work / "data.xp3", ignored)) {
		problem = "There is no data.xp3 in the game folder.";
		return false;
	}
	fs::create_symlink(saves, work / "savedata", ignored);
	auto script = [&](const char *path, std::string &name) {
		if (!path || !*path) return;
		const fs::path file(path);
		std::error_code failed;
		if (fs::copy_file(file, work / file.filename(), failed) && !failed) name = file.filename().string();
	};
	script(config.compat_path, e.compat_name);
	script(config.hook_path, e.hook_name);
	script(config.touch_path, e.touch_name);
	script(config.autosave_path, e.auto_name);
	script(config.choices_path, e.choices_name);
	if (config.font_path && *config.font_path) fs::create_symlink(fs::path(config.font_path), work / "default.ttf", ignored);
	return true;
}
#endif

// Runs TJS in the game; false when the game is not there or the script threw.
bool evaluate(const std::string &script, std::string &out) {
	std::vector<char> buffer(size_t(1) << 18);
	int status = shiorikrkr_eval(script.c_str(), buffer.data(), uint32_t(buffer.size()));
	out = buffer.data();
	return status == 0;
}

// The scripts are run as soon as the game's window object exists, which is before the first
// text; until then every frame asks. First what the patch's scripts miss on this engine
// (without it the game stops in the prologue), then the mining hook.
void install_hook(OreEngine &e) {
	if (e.hooked || (e.hook_name.empty() && e.compat_name.empty() && e.touch_name.empty() && e.choices_name.empty())
	    || e.hook_tries > 1800)
		return;
	++e.hook_tries;
	std::string out;
	if (!evaluate("typeof(global.kag)", out) || out != "Object") return;
	e.hooked = true;
	if (!e.compat_name.empty()) {
		bool ran = evaluate("Scripts.execStorage(System.exePath + \"" + e.compat_name + "\")", out);
		std::string given;
		if (ran && evaluate("global.__compat", given)) log_info("compat: the window got %s", given.c_str());
		else log_info("compat: not running (%s)", out.c_str());
	}
	if (!e.hook_name.empty()) {
		bool ran = evaluate("Scripts.execStorage(System.exePath + \"" + e.hook_name + "\")", out);
		std::string version;
		if (ran && evaluate("global.__mine.version", version)) log_info("mining hook: version %s, at frame %d", version.c_str(), e.hook_tries);
		else log_info("mining hook: not running (%s)", out.c_str());
	}
	if (!e.touch_name.empty()) {
		bool ran = evaluate("Scripts.execStorage(System.exePath + \"" + e.touch_name + "\")", out);
		std::string version;
		if (ran && evaluate("global.__touch.version", version)) log_info("sliders for a finger: version %s", version.c_str());
		else {
			log_info("sliders for a finger: not running (%s)", out.c_str());
			e.touch_name.clear();
		}
	}
	if (!e.auto_name.empty() && e.auto_lines > 0) {
		bool ran = evaluate("Scripts.execStorage(System.exePath + \"" + e.auto_name + "\")", out);
		std::string started;
		if (ran && evaluate("global.__auto.start(" + std::to_string(e.auto_lines) + "," + (e.resume ? "1" : "0") + ")", started)
		    && started == "1") {
			e.auto_on = true;
			e.resuming = e.resume;
			log_info("auto save: on%s", e.resume ? ", going on from the save" : "");
		} else {
			log_info("auto save: not running (%s)", ran ? started.c_str() : out.c_str());
		}
	}
	if (!e.choices_name.empty()) {
		bool ran = evaluate("Scripts.execStorage(System.exePath + \"" + e.choices_name + "\")", out);
		std::string version;
		if (ran && evaluate("global.__choice.version", version)) e.choices_waiting = true;
		else log_info("save at every choice: not running (%s)", out.c_str());
	}
	if (!e.probe_name.empty()) {
		bool ran = e.probe_before.empty() || evaluate(e.probe_before, out);
		ran = ran && evaluate("Scripts.execStorage(System.exePath + \"" + e.probe_name + "\"), 1", out);
		log_info("probe: %s", ran ? "the driver runs" : ("the driver does not run (" + out + ")").c_str());
	}
}

// The save at every choice ties itself to the game's flow chart and its choices; asked every
// frame until both are there (they are within the first frames), a minute of frames at most.
void choices_step(OreEngine &e) {
	std::string out;
	if (evaluate("global.__choice.start()", out) && out == "1") {
		e.choices_waiting = false;
		log_info("save at every choice: on, %d frames after the scripts ran", e.choices_tries);
	} else if (++e.choices_tries >= 3600) {
		e.choices_waiting = false;
		std::string problem;
		evaluate("global.__choice.problem", problem);
		log_info("save at every choice: the game's choices were not found (%s)", problem.c_str());
	}
}

// The copy kept beside the auto save. The game writes its save over the one before, in place,
// and a device that loses power in that moment comes back with a file nobody can read; the
// reader's place would be gone. So the save as it stands is made certain and copied to a
// second file (whole, or not at all) whenever it is another than the one the copy was made
// of: when a start has read it, when the app leaves the screen, and once a minute of reading.
void keep_place(OreEngine &e, const char *when) {
	if (e.auto_file.empty()) return;
	const ore::FileStamp now = ore::file_stamp(e.auto_file);
	if (!now.there() || now.size == 0 || now == e.kept_of) return;
	e.kept_of = now;
	ore::sync_file(e.auto_file);
	if (ore::keep_copy(e.auto_file, e.auto_kept)) log_info("auto save: a copy is kept (%s, %lld bytes)", when, (long long)now.size);
	else log_warn("auto save: the copy could not be written (%s)", when);
}

// Going on from the auto save: asked every frame until the game's start script is through and
// the save is loaded, or there is none. The start script takes a second or two; after a
// minute of frames the game is left to its title.
void resume_step(OreEngine &e) {
	std::string out;
	if (evaluate("global.__auto.resume()", out) && out == "0" && ++e.resume_tries < 3600) return;
	e.resuming = false;
	if (out == "1") {
		log_info("auto save: the game goes on from the save, %d frames after its start", e.resume_tries);
		keep_place(e, "the save was read");
	} else if (out == "0") {
		// Given up: the script saves again from here on.
		evaluate("global.__auto.want = false", out);
		log_info("auto save: the game's start script did not end; the save is left alone");
	} else {
		std::string problem;
		evaluate("global.__auto.problem", problem);
		// A save that is there and cannot be read: once, the copy kept before it takes its
		// place and the game is asked again. (The script has left the game at its title, or
		// on the way there; it loads once the title's script has begun, as at any start.)
		if (starts_with(problem, "resume:") && !e.kept_used && ore::file_stamp(e.auto_kept).there()) {
			e.kept_used = true;
			std::string asked;
			if (ore::keep_copy(e.auto_kept, e.auto_file) && evaluate("global.__auto.problem = \"\", global.__auto.want = true, 1", asked)) {
				e.resuming = true;
				e.resume_tries = 0;
				log_info("auto save: the save could not be read (%s); going on from the copy kept before it", problem.c_str());
				return;
			}
		}
		// What is there now is not worth a copy; the next save is.
		e.kept_of = ore::file_stamp(e.auto_file);
		log_info("auto save: no save to go on from (%s) %s", out.c_str(), problem.c_str());
	}
}

// The auto save, asked for: before the game is paused or closed. Not while the game waits
// inside a frame for the answer to a message box: its scripts are in the middle of a step.
void save_place(OreEngine &e) {
	if (!e.started || e.quit || !e.auto_on || e.asking) return;
	std::string out;
	if (evaluate("global.__auto.save(1)", out)) log_info("auto save: %s", out == "1" ? "saved" : "nothing new to save");
	if (!e.resuming) keep_place(e, "the app leaves the screen");
}

void take_picture(OreEngine &e) {
	shiorikrkr_frame_t frame = {};
	if (!shiorikrkr_frame(&frame) || !frame.pixels || frame.width <= 0 || frame.height <= 0) return;
	const bool as_is = frame.format == SHIORIKRKR_FRAME_BGRA && frame.pitch == frame.width * 4;
	// A picture that was copied and has not changed since is not copied again: every step of a
	// page that stands still, where the engine draws on the CPU (Android).
	if (!as_is && e.pixels && e.pixels == e.converted.data() && frame.serial == e.serial && frame.width == e.width &&
	    frame.height == e.height)
		return;
	e.width = frame.width;
	e.height = frame.height;
	e.serial = frame.serial;
	if (as_is) {
		e.pixels = frame.pixels;
		return;
	}
	e.converted.resize(size_t(frame.width) * size_t(frame.height) * 4);
	const bool bgra = frame.format == SHIORIKRKR_FRAME_BGRA;
	for (int y = 0; y < frame.height; ++y) {
		const uint8_t *from = frame.pixels + size_t(y) * size_t(frame.pitch);
		uint8_t *to = e.converted.data() + size_t(y) * size_t(frame.width) * 4;
		for (int x = 0; x < frame.width; ++x, from += 4, to += 4) {
			to[0] = bgra ? from[0] : from[2];
			to[1] = from[1];
			to[2] = bgra ? from[2] : from[0];
			to[3] = 255;
		}
	}
	e.pixels = e.converted.data();
}

// A place of the picture as the engine takes it: 0...1 on each axis.
void place(const OreEngine &e, float &x, float &y) {
	int32_t w = 0, h = 0;
	shiorikrkr_canvas_size(&w, &h);
	if (w <= 0 || h <= 0) w = e.width > 0 ? e.width : 800, h = e.height > 0 ? e.height : 600;
	x = (float(e.mouse_x) + 0.5f) / float(w);
	y = (float(e.mouse_y) + 0.5f) / float(h);
}

bool takes_input(const OreEngine *e) {
	return e && e->started && !e->quit && !e->hold && !e->paused;
}

void put16(std::string &out, uint32_t v) {
	out.push_back(char(v & 0xff));
	out.push_back(char((v >> 8) & 0xff));
}

void put32(std::string &out, uint32_t v) {
	put16(out, v & 0xffff);
	put16(out, v >> 16);
}

// A line's voice as the game plays it, as a WAV file: the engine decodes
// whatever format the game keeps it in, and the kit's host makes of the WAV
// what Anki plays (kit/apple/apple_kit_host.mm).
std::string voice_wav(const std::string &storage) {
	if (storage.empty()) return {};
	int16_t *samples = nullptr;
	uint32_t frames = 0, rate = 0, channels = 0;
	if (shiorikrkr_decode_sound(storage.c_str(), &samples, &frames, &rate, &channels) != 0 || !samples) return {};
	std::string wav;
	if (frames > 0 && channels > 0 && channels <= 2) {
		const uint32_t bytes = frames * channels * 2;
		wav.reserve(44 + bytes);
		wav += "RIFF";
		put32(wav, 36 + bytes);
		wav += "WAVEfmt ";
		put32(wav, 16);
		put16(wav, 1);
		put16(wav, channels);
		put32(wav, rate);
		put32(wav, rate * channels * 2);
		put16(wav, channels * 2);
		put16(wav, 16);
		wav += "data";
		put32(wav, bytes);
		wav.append(reinterpret_cast<const char *>(samples), bytes);
	}
	shiorikrkr_free(samples);
	return wav;
}

// The picture as it stands, as a JPEG.
std::string picture_jpeg(const OreEngine &e) {
	if (!e.pixels || e.width <= 0 || e.height <= 0) return {};
	// The picture's bytes are B, G, R, A: on these machines that is the 32-bit pixel the kit takes.
	std::vector<uint32_t> pixels(size_t(e.width) * size_t(e.height));
	memcpy(pixels.data(), e.pixels, pixels.size() * 4);
	std::vector<uint8_t> jpeg = ore::mining_jpeg(pixels.data(), e.width, e.height, 85);
	return std::string(reinterpret_cast<const char *>(jpeg.data()), jpeg.size());
}

// The picture a check's driver asked for, as a JPEG in the probe's folder.
void write_shot(OreEngine &e) {
	const std::string jpeg = picture_jpeg(e);
	const std::string path = e.probe_out + "/" + e.shot_name + ".jpg";
	FILE *file = jpeg.empty() ? nullptr : fopen(path.c_str(), "wb");
	const bool written = file && fwrite(jpeg.data(), 1, jpeg.size(), file) == jpeg.size();
	if (file) fclose(file);
	log_info("probe: picture %s %dx%d %s", e.shot_name.c_str(), e.width, e.height, written ? "written" : "NOT written");
	e.shot_name.clear();
}

}  // namespace

extern "C" {

OreEngine *ore_create(const OreConfig *config, char *err, int err_len) {
	if (!config || !config->data_dir || !config->save_dir || !config->work_dir) {
		say(err, err_len, "The game was given no folders.");
		return nullptr;
	}
	if (running) {
		say(err, err_len, "The game is running already.");
		return nullptr;
	}
	OreEngine *e = new OreEngine;
	std::string problem;
	if (!lay_out(*config, *e, problem)) {
		say(err, err_len, problem);
		delete e;
		return nullptr;
	}
	e->work_dir = config->work_dir;
	e->auto_lines = config->autosave_lines > 0 ? config->autosave_lines : 0;
	if (e->auto_lines > 0) {
		e->auto_file = std::string(config->save_dir) + "/data1200.ksd";
		e->auto_kept = e->auto_file + ".kept";
	}
	e->resume = e->auto_lines > 0 && config->resume != 0;
	// A start that does not go on from the save has not read it: what is there now is not
	// copied, only what the game writes from here on.
	if (!e->resume && !e->auto_file.empty()) e->kept_of = ore::file_stamp(e->auto_file);
	// The patch's scripts take their phone path when the system names itself as one: saves in
	// the game's own folder, no questions about folders, the plugins a phone runtime has.
	// The patch's high-resolution mode is one its scripts turn on for Kirikiri Z alone, with a
	// value of the script preprocessor; here the engine is told that value itself, and the
	// scripts do the rest (a picture of 1280x960 over the game's own coordinates).
	const char *arguments[] = {"-osname=iPhone OS", "-ppvalues=HD_MODE=1"};
	shiorikrkr_config_t engine = {};
	engine.struct_size = sizeof engine;
	engine.game_root = config->work_dir;
	engine.exe_name = "Fate.exe";
	engine.arguments = arguments;
	engine.argument_count = e->hd ? 2 : 1;
	engine.log = engine_log;
	engine.log_context = e;
	engine.message = engine_message;
	engine.message_context = e;
	int status = shiorikrkr_start(&engine);
	if (status != SHIORIKRKR_OK) {
		std::string text = "The game did not start";
		if (status == SHIORIKRKR_ERROR_STATE) text += " (the engine runs one game for each start of the app: close the app and open it again)";
		if (!e->error.empty()) text += ": " + e->error;
		else if (!e->log.empty()) text += ": " + e->log.back();
		say(err, err_len, text + ".");
		delete e;
		return nullptr;
	}
	e->error.clear();
	e->started = true;
	running = e;
	return e;
}

void ore_destroy(OreEngine *e) {
	if (!e) return;
	save_place(*e);
	if (e->started) shiorikrkr_stop();
	if (running == e) running = nullptr;
	delete e;
}

int ore_frame(OreEngine *e, int64_t) {
	if (!e || !e->started) return -1;
	if (e->quit) return 1;
	// A frame that waits for a message box's answer is still running.
	if (e->paused || e->asking) return 0;
	if (!shiorikrkr_tick()) {
		e->quit = true;
		return 1;
	}
	install_hook(*e);
	if (e->choices_waiting) choices_step(*e);
	if (e->resuming) resume_step(*e);
	take_picture(*e);
	if (e->shot_wait > 0 && --e->shot_wait == 0) write_shot(*e);
	if (e->auto_on && !e->resuming) {
		const auto now = std::chrono::steady_clock::now();
		if (now - e->kept_looked >= std::chrono::seconds(60)) {
			e->kept_looked = now;
			keep_place(*e, "a minute of reading");
		}
	}
	return 0;
}

int ore_probe(OreEngine *e, const char *folder) {
	if (!e || !folder || !*folder || e->hooked) return 0;
	const std::string from = std::string(folder) + "/probe.tjs", to = e->work_dir + "/fate_probe.tjs";
	std::string script, before;
	auto read = [](const std::string &path, std::string &text) {
		FILE *file = fopen(path.c_str(), "rb");
		if (!file) return false;
		char buffer[4096];
		for (size_t got; (got = fread(buffer, 1, sizeof buffer, file)) > 0;) text.append(buffer, got);
		fclose(file);
		return true;
	};
	if (!read(from, script) || script.empty()) return 0;
	FILE *copy = fopen(to.c_str(), "wb");
	const bool copied = copy && fwrite(script.data(), 1, script.size(), copy) == script.size();
	if (copy) fclose(copy);
	if (!copied) return 0;
	read(std::string(folder) + "/before.txt", before);
	while (!before.empty() && (before.back() == '\n' || before.back() == '\r' || before.back() == ' ')) before.pop_back();
	e->probe_before = before;
	e->probe_out = std::string(folder) + "/out";
	mkdir(e->probe_out.c_str(), 0770);
	e->probe_name = "fate_probe.tjs";
	e->probing = true;
	log_info("probe: %s", folder);
	return 1;
}

const char *ore_last_error(OreEngine *e) {
	return e ? e->error.c_str() : "";
}

const uint8_t *ore_framebuffer(OreEngine *e, int *width, int *height) {
	if (!e || !e->pixels) return nullptr;
	if (width) *width = e->width;
	if (height) *height = e->height;
	return e->pixels;
}

uint64_t ore_frame_serial(OreEngine *e) {
	return e ? e->serial : 0;
}

void ore_mouse_move(OreEngine *e, int x, int y) {
	if (!e) return;
	e->mouse_x = x;
	e->mouse_y = y;
	if (!takes_input(e)) return;
	float px = 0, py = 0;
	place(*e, px, py);
	shiorikrkr_pointer(SHIORIKRKR_POINTER_MOVED, px, py, SHIORIKRKR_BUTTON_LEFT);
}

void ore_mouse_button(OreEngine *e, int button, int down) {
	// A button that went down before the popup opened still comes up.
	if (!e || !e->started || e->quit || (down && !takes_input(e))) return;
	float px = 0, py = 0;
	place(*e, px, py);
	shiorikrkr_pointer(down ? SHIORIKRKR_POINTER_DOWN : SHIORIKRKR_POINTER_UP, px, py,
	                   button == 1 ? SHIORIKRKR_BUTTON_RIGHT : button == 2 ? SHIORIKRKR_BUTTON_MIDDLE : SHIORIKRKR_BUTTON_LEFT);
}

int ore_touch_knob(OreEngine *e, int x, int y, int *press_x, int *press_y, int *vertical) {
	if (!takes_input(e) || !e->hooked || e->touch_name.empty() || e->width <= 0 || e->height <= 0) return 0;
	std::string out;
	if (!evaluate("global.__touch.knob(" + std::to_string(x) + "," + std::to_string(y) + "," + std::to_string(e->width) + ","
	              + std::to_string(e->height) + ")", out))
		return 0;
	ore::json::Value knob;
	if (!ore::json::parse(out, knob) || !knob.is_object() || int(knob.number("knob")) != 1) return 0;
	if (press_x) *press_x = int(knob.number("x"));
	if (press_y) *press_y = int(knob.number("y"));
	if (vertical) *vertical = int(knob.number("vertical")) != 0;
	return 1;
}

void ore_mouse_wheel(OreEngine *e, int delta) {
	if (!takes_input(e)) return;
	float px = 0, py = 0;
	place(*e, px, py);
	shiorikrkr_wheel(float(delta) / 120.0f, px, py);
}

void ore_key(OreEngine *e, int vk, int down) {
	if (!e || !e->started || e->quit || (down && !takes_input(e))) return;
	shiorikrkr_key(vk, down ? 1 : 0);
}

void ore_set_ui_callbacks(OreEngine *e, void *ctx, OreDialogCallback dialog) {
	if (!e) return;
	e->ui_ctx = ctx;
	e->dialog = dialog;
}

void ore_answer_dialog(OreEngine *e, int result) {
	if (!e) return;
	e->answer = result;
	e->asking = false;
}

void ore_set_paused(OreEngine *e, int paused) {
	if (!e) return;
	if (paused && !e->paused) save_place(*e);
	e->paused = paused != 0;
}

void ore_app_opened_with(const char *link) {
	if (link && *link) ore::AppReturns::shared().opened_with(link);
}

// ---- mining in the game (api/ore_kit.h): the functions that take the game ----

void ore_set_kit(OreEngine *e, OreKit *kit) {
	if (e) e->kit = kit;
}

int ore_text_tap(OreEngine *e, int x, int y, char **json) {
	*json = nullptr;
	if (!e || !e->started || e->quit || !e->hooked || e->hook_name.empty() || !e->kit || !e->kit->kit->direct()) return 0;
	std::string out;
	// The place is in the pixels of the picture; the hook counts in the game's own
	// coordinates, which the high-resolution mode keeps at 800x600 under a larger picture.
	if (!evaluate("global.__mine.tap(" + std::to_string(x) + "," + std::to_string(y) + "," + std::to_string(e->width) + ","
	              + std::to_string(e->height) + ")", out))
		return 0;
	ore::json::Value tap;
	if (!ore::json::parse(out, tap) || !tap.is_object()) return 0;
#if DEBUG
	log_info("mining: tap %d,%d -> %.160s", x, y, out.c_str());
#endif
	if (int(tap.number("hit")) != 1) return 0;

	// The line is handed to the kit with its voice and the picture. The same line tapped
	// again is the same line: its voice and picture are there.
	const std::string sentence = tap.str("sentence");
	const std::string key = tap.str("page") + "\n" + std::to_string(int(tap.number("start"))) + "\n" + tap.str("voice");
	if (!e->captured_id || key != e->captured) {
		ore::KitLine line;
		line.sentence = sentence;
		line.voice = voice_wav(tap.str("voiceFile"));
		if (!line.voice.empty()) line.voice_ending = "wav";
		line.picture = picture_jpeg(*e);
		log_info("mining: line held for the popup, voice %s (%zu bytes), picture %zu bytes",
		              tap.str("voiceFile").empty() ? "-" : tap.str("voiceFile").c_str(), line.voice.size(), line.picture.size());
		e->captured = key;
		e->captured_id = e->kit->kit->set_line(std::move(line));
	}

	ore::json::Value page = ore::json::Value::object();
	page.set("line", e->captured_id);
	page.set("text", tap.str("text"));
	page.set("index", int(tap.number("index")));
	page.set("rects", tap["rects"]);
	page.set("sentence", sentence);
	page.set("speaker", "");
	page.set("box", tap["box"]);
	page.set("screen", tap["screen"]);
	std::string text = ore::json::write(page);
	*json = static_cast<char *>(malloc(text.size() + 1));
	if (!*json) return 0;
	memcpy(*json, text.c_str(), text.size() + 1);
	return 1;
}

// While the popup is open the game stands at its click wait: no input reaches
// it. Its frames go on, so what moves keeps moving and what sounds goes on
// sounding.
void ore_set_reading_hold(OreEngine *e, int hold) {
	if (e) e->hold = hold != 0;
}

}  // extern "C"
