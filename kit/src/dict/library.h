// The dictionaries the player has: one file each in a folder of the app, a
// list of their order and which are on, and one import at a time. Lookups
// read the dictionaries that are on, in that order. A dictionary that says
// where its newest revision is told is kept up to date the way Yomitan does.
#pragma once

#include "dict/kit_config.h"
#if ORE_MINING_KIT

#include <atomic>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "dict/deinflector.h"
#include "dict/dictionary_db.h"
#include "util/json.h"

namespace ore::dict {

// What the import that runs or ran last is doing. An update (start_update) is
// one too: it goes through the dictionaries, and `title` is the one it is at.
struct ImportState {
	std::string state = "idle";  // idle, checking (an update asks for a revision), downloading, importing, done or failed
	std::string source;          // what is imported: a file's name or an address; empty for an update
	double progress = 0;         // from 0 to 1
	std::string title;           // the dictionary's title once it is known
	std::string error;           // why it failed
	bool update = false;
	std::vector<std::string> updated;  // the titles of the dictionaries an update has replaced
	struct Problem {
		std::string title, error;
	};
	std::vector<Problem> problems;     // the dictionaries it could not ask about or fetch, and why
	bool running() const { return state == "checking" || state == "downloading" || state == "importing"; }
};

// Whether a dictionary says where its newest revision is told and where it is downloaded.
bool can_update(const DictionaryInfo &info);
// Whether `latest` is a newer revision than `current`, as Yomitan compares them: numbers with dots
// between part by part when both have as many, anything else as text.
bool is_newer_revision(const std::string &current, const std::string &latest);

class DictionaryLibrary {
public:
	struct Installed {
		std::shared_ptr<DictionaryReader> reader;
		bool enabled = true;
	};
	// Gets the zip to import and returns its path: downloads it, telling how far
	// it is, or says where a file already is. Throws DictError when it cannot.
	using Fetch = std::function<std::string(const std::function<void(double)> &progress, const std::atomic<bool> &stop)>;
	// How an update reaches the addresses the dictionaries name. Both throw DictError when they cannot.
	struct UpdateSource {
		// The text of the index.json at an address.
		std::function<std::string(const std::string &url, const std::atomic<bool> &stop)> index;
		// Downloads the zip at an address and returns its path. The zip is removed after its import.
		std::function<std::string(const std::string &url, const std::function<void(double)> &progress, const std::atomic<bool> &stop)> zip;
	};

	// Reads what is in `folder`. An import that the end of the app cut short is thrown away.
	DictionaryLibrary(std::string folder, std::shared_ptr<const Deinflector> rules);
	// Stops an import that runs and waits for it.
	~DictionaryLibrary();
	DictionaryLibrary(const DictionaryLibrary &) = delete;
	DictionaryLibrary &operator=(const DictionaryLibrary &) = delete;

	// The dictionaries in their order.
	std::vector<Installed> installed() const;
	ImportState import_state() const;

	// Looks up the words `text` starts with in the dictionaries that are on (see look_up).
	json::Value lookup(const std::string &text) const;
	// The dictionaries that are on which have a stylesheet: [{"dictionary", "styles"}].
	json::Value styles() const;

	// Starts an import, unless one runs. The zip `fetch` gives is removed when
	// the import ends if `remove_zip`. False when an import runs already.
	bool start_import(const std::string &source, Fetch fetch, bool remove_zip);
	// Asks for each dictionary that can be updated whether there is a newer revision, and puts it in
	// the place of the one that is there, on or off as it was. False when an import runs already.
	// One the app began by itself (`automatic`) leaves no word when nothing was updated.
	bool start_update(UpdateSource source, bool automatic);
	// Whether it is time for the app to look by itself again: a week after the last time, a day
	// after one that could not download something, and at once when no address answered.
	bool update_due() const;
	void cancel_import();
	// Waits until no import runs (for tests and for leaving).
	void wait_import();

	// Puts the dictionaries in a new order and turns them on or off. The order
	// must name each dictionary once; false when it does not.
	bool arrange(const std::vector<std::string> &order, const std::vector<std::string> &disabled);
	// Removes a dictionary. False when there is none of that name.
	bool remove(const std::string &id);
	// A picture of a dictionary, by the dictionary's name in the folder or its
	// title. False when it has none at that path.
	bool media(const std::string &dictionary, const std::string &path, std::string &data, std::string &type) const;

private:
	bool start(ImportState first, std::function<void()> work);
	void run_import(std::string source, Fetch fetch, bool remove_zip);
	void run_update(UpdateSource source, bool automatic);
	bool install(const DictionaryInfo &info, const std::string &unfinished, const std::string *replaces = nullptr);
	void read_list();
	void save_locked() const;
	void update(ImportState state);

	std::string folder_;
	std::shared_ptr<const Deinflector> rules_;
	mutable std::mutex gate_;
	std::vector<Installed> installed_;
	int64_t look_again_ = 0;  // when update_due says so again, in seconds since 1970
	ImportState import_;
	std::thread job_;
	std::atomic<bool> stop_{false};
};

}  // namespace ore::dict

#endif  // ORE_MINING_KIT
