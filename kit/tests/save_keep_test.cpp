// Checks of save_keep.h (app/Sources/Native): the copy kept beside the auto save.
//   build/kit/save_keep_test
#include "save_keep.h"

#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>

namespace {

int checks = 0, failed = 0;

void check(bool ok, const char *what) {
	++checks;
	if (ok) return;
	++failed;
	std::cerr << "FAILED: " << what << "\n";
}

std::string read_all(const std::string &path) {
	std::ifstream in(path, std::ios::binary);
	std::ostringstream text;
	text << in.rdbuf();
	return text.str();
}

void write_all(const std::string &path, const std::string &bytes) {
	std::ofstream out(path, std::ios::binary | std::ios::trunc);
	out << bytes;
}

bool exists(const std::string &path) {
	return ore::file_stamp(path).there();
}

}  // namespace

int main() {
	char pattern[] = "/tmp/save_keep_test.XXXXXX";
	const char *made = mkdtemp(pattern);
	if (!made) {
		std::cerr << "no temporary folder\n";
		return 2;
	}
	const std::string folder = made;
	const std::string save = folder + "/data1200.ksd", kept = save + ".kept";

	// Nothing to copy.
	check(!ore::file_stamp(save).there(), "a file that is not there has no stamp");
	check(!ore::keep_copy(save, kept), "no file, no copy");
	check(!exists(kept) && !exists(kept + ".part"), "and nothing is left behind");
	check(!ore::sync_file(save), "a file that is not there cannot be made certain");
	check(!ore::file_stamp(folder).there(), "a folder is no file");

	// A first copy.
	std::string first(300000, 'a');
	for (size_t i = 0; i < first.size(); i += 7) first[i] = char('b' + i % 23);
	write_all(save, first);
	check(ore::file_stamp(save).there() && ore::file_stamp(save).size == int64_t(first.size()), "the stamp has the size");
	check(ore::sync_file(save), "the file is made certain");
	check(ore::keep_copy(save, kept), "the copy is made");
	check(read_all(kept) == first, "and is the file, byte for byte");
	check(!exists(kept + ".part"), "the unfinished name is gone");
	check(read_all(save) == first, "the file itself is as it was");

	// The stamp sees a change.
	const ore::FileStamp before = ore::file_stamp(save);
	check(before == ore::file_stamp(save), "two looks at the same file are equal");
	write_all(save, first + "more");
	check(before != ore::file_stamp(save), "a longer file is another file");

	// A copy over a copy.
	check(ore::keep_copy(save, kept) && read_all(kept) == first + "more", "the newer file takes the copy's place");

	// An empty file is not kept, and the copy before it stays.
	write_all(save, "");
	check(!ore::keep_copy(save, kept), "an empty file is not copied");
	check(read_all(kept) == first + "more", "the copy before it is still whole");
	check(!exists(kept + ".part"), "nothing unfinished is left");

	// Back the other way: the copy takes the place of a file that cannot be read.
	write_all(save, std::string("\x0e\x00garbage", 9));
	check(ore::keep_copy(kept, save) && read_all(save) == first + "more", "the copy is put in the file's place");
	check(read_all(kept) == first + "more", "and stays where it is");

	// A place that cannot be written to.
	check(!ore::keep_copy(save, folder + "/no-such-folder/copy"), "a copy that cannot be written is reported");
	check(read_all(save) == first + "more", "and the file is as it was");

	// A leftover of a copy that was cut short does not stand in the way.
	write_all(kept + ".part", "half");
	check(ore::keep_copy(save, kept) && read_all(kept) == first + "more" && !exists(kept + ".part"), "a leftover is written over");

	std::remove(save.c_str());
	std::remove(kept.c_str());
	rmdir(folder.c_str());
	std::cout << (checks - failed) << " of " << checks << " checks pass\n";
	return failed ? 1 : 0;
}
