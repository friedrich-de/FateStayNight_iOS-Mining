// The dictionaries the player has.
#include "dict/library.h"
#if ORE_MINING_KIT

#include <dirent.h>
#include <sys/stat.h>

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <ctime>
#include <fstream>
#include <random>
#include <sstream>

#include "dict/lookup.h"
#include "dict/yomitan_import.h"
#include "util/log.h"

namespace ore::dict {

namespace {

const char kListFile[] = "dictionaries.json";
const char kExtension[] = ".db";
const char kUnfinished[] = ".importing";
const int64_t kDay = 24 * 60 * 60, kLookEvery = 7 * kDay;

bool ends_with(const std::string &s, const char *suffix) {
	size_t n = strlen(suffix);
	return s.size() >= n && s.compare(s.size() - n, n, suffix) == 0;
}

bool exists(const std::string &path) {
	struct stat st;
	return stat(path.c_str(), &st) == 0;
}

void make_folders(const std::string &path) {
	for (size_t i = 1; i <= path.size(); ++i)
		if (i == path.size() || path[i] == '/') mkdir(path.substr(0, i).c_str(), 0755);
}

std::vector<std::string> files_in(const std::string &folder) {
	std::vector<std::string> names;
	if (DIR *dir = opendir(folder.c_str())) {
		while (dirent *entry = readdir(dir)) names.emplace_back(entry->d_name);
		closedir(dir);
	}
	std::sort(names.begin(), names.end());
	return names;
}

std::string new_id() {
	std::random_device device;
	static const char hex[] = "0123456789abcdef";
	std::string id;
	for (int i = 0; i < 8; ++i) {
		uint32_t part = device();
		for (int k = 0; k < 4; ++k) id += hex[(part >> (4 * k)) & 15];
	}
	return id;
}

bool same_dictionary(const DictionaryInfo &installed, const DictionaryInfo &imported) {
	return installed.title == imported.title || (!installed.index_url.empty() && installed.index_url == imported.index_url);
}

// The numbers of a revision like "2026.12.26.0", as they are written. False when it is not one.
bool numbers_of(const std::string &revision, std::vector<std::string> &parts) {
	parts.assign(1, std::string());
	for (char c : revision) {
		if (c == '.')
			parts.emplace_back();
		else if (c >= '0' && c <= '9')
			parts.back() += c;
		else
			return false;
	}
	return std::none_of(parts.begin(), parts.end(), [](const std::string &part) { return part.empty(); });
}

// A file that goes when this does.
struct Scratch {
	std::string path;
	~Scratch() {
		if (!path.empty()) ::remove(path.c_str());
	}
};

// Says how far something is, at most every hundredth.
std::function<void(double)> every_hundredth(std::function<void(double)> say) {
	return [say = std::move(say), shown = std::make_shared<double>(-1)](double value) {
		if (value - *shown < 0.01 && value < 1) return;
		*shown = value;
		say(std::min(1.0, std::max(0.0, value)));
	};
}

}  // namespace

bool can_update(const DictionaryInfo &info) {
	return !info.index_url.empty() && !info.download_url.empty();
}

bool is_newer_revision(const std::string &current, const std::string &latest) {
	std::vector<std::string> here, there;
	if (!numbers_of(current, here) || !numbers_of(latest, there) || here.size() != there.size()) return current < latest;
	for (size_t i = 0; i < here.size(); ++i) {
		// Compared as they are written, so that no number is too long.
		std::string a = here[i].substr(std::min(here[i].find_first_not_of('0'), here[i].size()));
		std::string b = there[i].substr(std::min(there[i].find_first_not_of('0'), there[i].size()));
		if (a != b) return a.size() != b.size() ? a.size() < b.size() : a < b;
	}
	return false;
}

DictionaryLibrary::DictionaryLibrary(std::string folder, std::shared_ptr<const Deinflector> rules)
    : folder_(std::move(folder)), rules_(std::move(rules)) {
	make_folders(folder_);
	for (const std::string &name : files_in(folder_))
		if (ends_with(name, kUnfinished)) ::remove((folder_ + "/" + name).c_str());
	read_list();
}

DictionaryLibrary::~DictionaryLibrary() {
	stop_ = true;
	if (job_.joinable()) job_.join();
}

std::vector<DictionaryLibrary::Installed> DictionaryLibrary::installed() const {
	std::lock_guard<std::mutex> lock(gate_);
	return installed_;
}

ImportState DictionaryLibrary::import_state() const {
	std::lock_guard<std::mutex> lock(gate_);
	return import_;
}

json::Value DictionaryLibrary::lookup(const std::string &text) const {
	// The readers are held until the lookup ends: one replaced or removed meanwhile keeps its file until then.
	std::vector<std::shared_ptr<DictionaryReader>> readers;
	for (const Installed &item : installed())
		if (item.enabled) readers.push_back(item.reader);
	return look_up(text, readers, *rules_);
}

json::Value DictionaryLibrary::styles() const {
	json::Value list = json::Value::array();
	for (const Installed &item : installed()) {
		if (!item.enabled || item.reader->styles().empty()) continue;
		json::Value entry = json::Value::object();
		entry.set("dictionary", item.reader->info().title);
		entry.set("styles", item.reader->styles());
		list.push(std::move(entry));
	}
	return list;
}

bool DictionaryLibrary::start(ImportState first, std::function<void()> work) {
	std::lock_guard<std::mutex> lock(gate_);
	if (import_.running()) return false;
	if (job_.joinable()) job_.join();
	stop_ = false;
	import_ = std::move(first);
	job_ = std::thread(std::move(work));
	return true;
}

bool DictionaryLibrary::start_import(const std::string &source, Fetch fetch, bool remove_zip) {
	ImportState first;
	first.state = "downloading";
	first.source = source;
	return start(std::move(first), [this, source, fetch = std::move(fetch), remove_zip] { run_import(source, fetch, remove_zip); });
}

bool DictionaryLibrary::start_update(UpdateSource source, bool automatic) {
	ImportState first;
	first.state = "checking";
	first.update = true;
	return start(std::move(first), [this, source = std::move(source), automatic] { run_update(source, automatic); });
}

bool DictionaryLibrary::update_due() const {
	std::lock_guard<std::mutex> lock(gate_);
	// A clock that was set back does not put the next look off for ever.
	int64_t left = look_again_ - int64_t(time(nullptr));
	return left <= 0 || left > kLookEvery;
}

void DictionaryLibrary::cancel_import() {
	std::lock_guard<std::mutex> lock(gate_);
	if (import_.running()) stop_ = true;
}

void DictionaryLibrary::wait_import() {
	std::thread job;
	{
		std::lock_guard<std::mutex> lock(gate_);
		job = std::move(job_);
	}
	if (job.joinable()) job.join();
}

void DictionaryLibrary::update(ImportState state) {
	std::lock_guard<std::mutex> lock(gate_);
	import_ = std::move(state);
}

void DictionaryLibrary::run_import(std::string source, Fetch fetch, bool remove_zip) {
	std::string id = new_id();
	Scratch zip, unfinished{folder_ + "/" + id + kUnfinished};
	auto state = [&](const char *name) {
		ImportState s;
		s.state = name;
		s.source = source;
		return s;
	};
	auto progress_of = [&](const char *name) {
		return every_hundredth([this, base = state(name)](double value) {
			ImportState s = base;
			s.progress = value;
			update(std::move(s));
		});
	};
	try {
		std::string path = fetch(progress_of("downloading"), stop_);
		if (remove_zip) zip.path = path;
		if (stop_) throw ImportStopped();
		update(state("importing"));
		DictionaryInfo info = import_yomitan(path, unfinished.path, id, progress_of("importing"), stop_);
		install(info, unfinished.path);
		ImportState done = state("done");
		done.progress = 1;
		done.title = info.title;
		update(std::move(done));
		log_info("mining: imported the dictionary %s (%lld words, %lld frequencies, %lld pitch accents)", info.title.c_str(),
		         (long long)info.terms, (long long)info.frequencies, (long long)info.pitches);
	} catch (const std::exception &error) {
		// Whatever went wrong, the import ends, so that the next one may start.
		log_warn("mining: could not import a dictionary: %s", error.what());
		ImportState failed = state("failed");
		failed.error = error.what();
		update(std::move(failed));
	}
}

void DictionaryLibrary::run_update(UpdateSource source, bool automatic) {
	std::vector<DictionaryInfo> asked;
	for (const Installed &item : installed())
		if (can_update(item.reader->info())) asked.push_back(item.reader->info());

	ImportState now;
	now.update = true;
	auto say = [&](const char *state, double progress) {
		now.state = state;
		now.progress = progress;
		update(now);
	};
	bool answered = asked.empty(), again = false;  // `again`: a download broke off and is worth another try soon
	try {
		for (size_t i = 0; i < asked.size(); ++i) {
			const DictionaryInfo &info = asked[i];
			bool downloading = false;
			try {
				if (stop_) throw ImportStopped();
				now.title = info.title;
				say("checking", double(i) / double(asked.size()));
				DictionaryInfo latest = read_index(source.index(info.index_url, stop_));
				if (latest.revision.empty()) throw DictError("The address for its updates tells no revision.");
				answered = true;
				if (!is_newer_revision(info.revision, latest.revision)) continue;

				std::string id = new_id();
				Scratch zip, unfinished{folder_ + "/" + id + kUnfinished};
				auto progress_of = [&](const char *state) { return every_hundredth([&say, state](double value) { say(state, value); }); };
				say("downloading", 0);
				downloading = true;
				zip.path = source.zip(latest.download_url.empty() ? info.download_url : latest.download_url, progress_of("downloading"), stop_);
				downloading = false;
				if (stop_) throw ImportStopped();
				// The announcement can be there a little before the dictionary itself.
				std::string there = read_zip_index(zip.path).revision;
				if (!is_newer_revision(info.revision, there))
					throw DictError("Revision " + latest.revision + " is announced, but its download still gives revision " + there + ".");
				say("importing", 0);
				DictionaryInfo made = import_yomitan(zip.path, unfinished.path, id, progress_of("importing"), stop_);
				if (install(made, unfinished.path, &info.id)) {
					now.updated.push_back(made.title);
					log_info("mining: updated the dictionary %s from revision %s to %s", made.title.c_str(), info.revision.c_str(), made.revision.c_str());
				}
			} catch (const ImportStopped &) {
				throw;
			} catch (const std::exception &error) {
				if (stop_) throw ImportStopped();
				log_warn("mining: could not update the dictionary %s: %s", info.title.c_str(), error.what());
				now.problems.push_back({info.title, error.what()});
				again = again || downloading;
			}
		}
		now.title.clear();
		if (answered) {
			std::lock_guard<std::mutex> lock(gate_);
			look_again_ = int64_t(time(nullptr)) + (again ? kDay : kLookEvery);
			save_locked();
		}
		if (automatic && now.updated.empty())
			update(ImportState());
		else
			say("done", 1);
	} catch (const std::exception &error) {
		// It was stopped. What was updated stays so, and the next look is as due as it was.
		now.title.clear();
		now.error = stop_ ? "The update was stopped." : error.what();
		say("failed", 0);
	}
}

bool DictionaryLibrary::install(const DictionaryInfo &info, const std::string &unfinished, const std::string *replaces) {
	// Puts an imported dictionary in place. One with the same title, or a newer revision of one from
	// the same address, takes the place of the old one, on or off as it was. With `replaces` it takes
	// the place of that one, or none when that was removed meanwhile: then the answer is false.
	std::string path = folder_ + "/" + info.id + kExtension;
	if (rename(unfinished.c_str(), path.c_str()) != 0) throw DictError("The imported dictionary could not be put in place.");
	auto reader = DictionaryReader::open(path);
	if (!reader) {
		::remove(path.c_str());
		throw DictError("The imported dictionary could not be opened.");
	}
	std::lock_guard<std::mutex> lock(gate_);
	bool replaced = false;
	for (Installed &item : installed_)
		if (replaces ? item.reader->info().id == *replaces : same_dictionary(item.reader->info(), info)) {
			item.reader->retire();
			item.reader = reader;
			replaced = true;
			break;
		}
	if (!replaced && replaces) {
		reader->retire();
		return false;
	}
	if (!replaced) installed_.push_back(Installed{reader, true});
	save_locked();
	return true;
}

bool DictionaryLibrary::arrange(const std::vector<std::string> &order, const std::vector<std::string> &disabled) {
	std::lock_guard<std::mutex> lock(gate_);
	if (order.size() != installed_.size()) return false;
	std::vector<Installed> next;
	for (const std::string &id : order) {
		for (const Installed &item : next)
			if (item.reader->info().id == id) return false;
		auto found = std::find_if(installed_.begin(), installed_.end(), [&](const Installed &item) { return item.reader->info().id == id; });
		if (found == installed_.end()) return false;
		next.push_back(Installed{found->reader, std::find(disabled.begin(), disabled.end(), id) == disabled.end()});
	}
	installed_ = std::move(next);
	save_locked();
	return true;
}

bool DictionaryLibrary::remove(const std::string &id) {
	std::lock_guard<std::mutex> lock(gate_);
	auto found = std::find_if(installed_.begin(), installed_.end(), [&](const Installed &item) { return item.reader->info().id == id; });
	if (found == installed_.end()) return false;
	found->reader->retire();
	installed_.erase(found);
	save_locked();
	return true;
}

bool DictionaryLibrary::media(const std::string &dictionary, const std::string &path, std::string &data, std::string &type) const {
	type = media_type_of(path);
	if (type.empty()) return false;
	std::shared_ptr<DictionaryReader> reader;
	for (const Installed &item : installed())
		if (item.reader->info().id == dictionary || (!reader && item.reader->info().title == dictionary)) reader = item.reader;
	return reader && reader->media(path, data);
}

void DictionaryLibrary::read_list() {
	std::vector<std::pair<std::string, bool>> entries;
	bool has_list = false;
	{
		std::ifstream in(folder_ + "/" + kListFile, std::ios::binary);
		std::stringstream text;
		text << in.rdbuf();
		json::Value list;
		if (in && json::parse(text.str(), list) && list["dictionaries"].is_array()) {
			has_list = true;
			double again = list.number("lookAgain");
			if (again > 0 && again < 1e12) look_again_ = int64_t(again);
			for (const json::Value &entry : list["dictionaries"].items())
				if (!entry.str("id").empty()) entries.emplace_back(entry.str("id"), entry.boolean("enabled", true));
		} else if (in) {
			log_warn("mining: the list of dictionaries could not be read; the dictionaries are listed anew");
		}
	}
	// A file the list does not name was removed, but could not be deleted then. Without a list,
	// every file is a dictionary, on.
	for (const std::string &name : files_in(folder_)) {
		if (!ends_with(name, kExtension)) continue;
		std::string id = name.substr(0, name.size() - strlen(kExtension));
		if (std::any_of(entries.begin(), entries.end(), [&](const auto &entry) { return entry.first == id; })) continue;
		if (has_list)
			::remove((folder_ + "/" + name).c_str());
		else
			entries.emplace_back(id, true);
	}
	std::vector<std::string> seen;
	for (const auto &entry : entries) {
		if (std::find(seen.begin(), seen.end(), entry.first) != seen.end()) continue;
		seen.push_back(entry.first);
		std::string path = folder_ + "/" + entry.first + kExtension;
		if (!exists(path)) continue;
		auto reader = DictionaryReader::open(path);
		if (reader && reader->info().id == entry.first)
			installed_.push_back(Installed{reader, entry.second});
		else
			log_warn("mining: a dictionary file could not be read and is left out");
	}
}

void DictionaryLibrary::save_locked() const {
	json::Value list = json::Value::object();
	json::Value &items = list.set("dictionaries", json::Value::array());
	for (const Installed &item : installed_) {
		json::Value entry = json::Value::object();
		entry.set("id", item.reader->info().id);
		entry.set("enabled", item.enabled);
		items.push(std::move(entry));
	}
	list.set("lookAgain", look_again_);
	std::string file = folder_ + "/" + kListFile, next = file + ".new";
	{
		std::ofstream out(next, std::ios::binary | std::ios::trunc);
		out << json::write(list);
	}
	rename(next.c_str(), file.c_str());
}

}  // namespace ore::dict

#endif  // ORE_MINING_KIT
