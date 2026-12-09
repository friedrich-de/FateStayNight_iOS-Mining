/* C interface of the game for the Swift app.

   The game runs on KiriKit's engine (ShioriKrkr.framework, engine/README.md);
   this is the thin layer over it that the app's screens are written against.
   It keeps the names of the Oretsuba port's interface, which the app's
   screens and the mining kit (api/ore_kit.h) come from.

   Every function is called on the main thread, as the engine wants it. */
#ifndef ORE_API_H
#define ORE_API_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct OreEngine OreEngine;

typedef struct OreConfig {
	const char *data_dir;  /* the folder with the game's archives (data.xp3 ...) */
	const char *save_dir;  /* writable folder for saves and settings */
	const char *work_dir;  /* writable folder the game is laid out in: links to the archives, the saves, the hook */
	const char *compat_path; /* what the patch's scripts miss on this engine (hook/fate_compat.tjs), or NULL */
	const char *hook_path; /* the mining hook (hook/fate_mining.tjs), or NULL */
	const char *touch_path; /* the game's sliders for a finger (hook/fate_touch.tjs), or NULL */
	const char *font_path; /* a font for text the game draws without one of its own, or NULL */
	const char *autosave_path; /* the auto save's script (hook/fate_autosave.tjs), or NULL */
	int autosave_lines;    /* above 0: the game saves by itself when so many lines were read and a new page was begun
	                          (1: at every page), and when it is paused or closed */
	int resume;            /* 1: the game goes on from that save, when there is one */
	const char *choices_path; /* the save at every choice (hook/fate_choices.tjs), or NULL: the game writes none */
	int hd;                /* 1: the patch's high-resolution pictures, when patch_hd.xp3 is in the game folder */
} OreConfig;

/* Starts the game. Returns NULL on failure with a UTF-8 message in err. One
   game runs at a time. */
OreEngine *ore_create(const OreConfig *config, char *err, int err_len);
void ore_destroy(OreEngine *engine);

/* Runs one frame. Returns 0 to keep going, 1 when the game has quit, -1 on a
   failure (see ore_last_error). */
int ore_frame(OreEngine *engine, int64_t now_ms);
const char *ore_last_error(OreEngine *engine);

/* The game's picture as BGRA, rows of width * 4 bytes, valid until the next
   ore_frame. NULL before the first one. */
const uint8_t *ore_framebuffer(OreEngine *engine, int *width, int *height);
/* Changes whenever the picture did. */
uint64_t ore_frame_serial(OreEngine *engine);

/* Input in the pixels of the game's picture. */
void ore_mouse_move(OreEngine *engine, int x, int y);
void ore_mouse_button(OreEngine *engine, int button /*0 left,1 right,2 middle*/, int down);
void ore_mouse_wheel(OreEngine *engine, int delta /* +120 = away from the user */);
/* A finger came down at a place of the picture. 1 when it is on one of the game's sliders or
   on the slider's bar (hook/fate_touch.tjs): the mouse is then to be pressed at (*press_x,
   *press_y), the middle of the slider's knob, and moved with the finger until that is lifted,
   along the bar only (*vertical: 0 = left and right, 1 = up and down). 0 when it is not. */
int ore_touch_knob(OreEngine *engine, int x, int y, int *press_x, int *press_y, int *vertical);
/* Windows virtual-key codes (VK_RETURN=0x0D, VK_CONTROL=0x11, ...). */
void ore_key(OreEngine *engine, int vk, int down);

/* A message box the game asks for (called inside ore_frame). kind: 0 = OK,
   1 = Yes/No. The frame waits until the app has answered with
   ore_answer_dialog (1 = OK/Yes, 0 = No). */
typedef void (*OreDialogCallback)(void *ctx, const char *utf8_text, int kind);
void ore_set_ui_callbacks(OreEngine *engine, void *ctx, OreDialogCallback dialog);
void ore_answer_dialog(OreEngine *engine, int result);

/* App lifecycle: a paused game runs no frames. With the auto save on, the game is saved
   before it is paused and before it is destroyed. */
void ore_set_paused(OreEngine *engine, int paused);

/* For checks only (tools/sweep, docs/DEVELOPING.md): a driver script that is run in the game
   after the app's own scripts. `folder` holds probe.tjs, the driver, and may hold before.txt,
   one TJS expression that is evaluated before it (UTF-8). While a driver runs, a message box
   of the game is logged and answered at once, the driver's log lines that begin with SWEEP- or
   PROBE- go to the app's log, and a line "PROBE-SHOT <name>" has the picture written to
   <folder>/out/<name>.jpg four frames later. To be called right after ore_create; 1 when the
   driver will run. The apps call it in builds for testing alone. */
int ore_probe(OreEngine *engine, const char *folder);

/* Cards for the Anki app on the same device (docs/ANKI_APPS.md). AnkiMobile
   answers by opening this app with a link of the app's own scheme: pass every
   link the app is opened with here (UTF-8). Any thread. */
void ore_app_opened_with(const char *link);

#ifdef __cplusplus
}
#endif

#endif
