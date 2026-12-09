// A second copy of a save, kept whole (docs/AUTOSAVE.md, "The copy kept beside the save").
//
// The game writes a save over the one before it, in place, and leaves it to the system when the
// bytes reach the disk. A device that loses power in that moment comes back with a file that
// cannot be read. These calls make a file's bytes certain and keep a copy that is either the
// whole file or the copy that was there before; nothing here knows what a save holds.
// Plain POSIX: iPhone, iPad, Android and the checks on a computer.
#pragma once

#include <cerrno>
#include <cstdint>
#include <cstdio>
#include <string>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace ore {

// When a file was written last and how long it is: two looks that are equal saw the same file.
struct FileStamp {
	int64_t written = 0;  // nanoseconds
	int64_t size = -1;    // -1: not there, or not a file
	bool there() const { return size >= 0; }
	bool operator==(const FileStamp &other) const { return written == other.written && size == other.size; }
	bool operator!=(const FileStamp &other) const { return !(*this == other); }
};

inline FileStamp file_stamp(const std::string &path) {
	struct stat s;
	FileStamp stamp;
	if (stat(path.c_str(), &s) != 0 || !S_ISREG(s.st_mode)) return stamp;
#if defined(__APPLE__)
	stamp.written = int64_t(s.st_mtimespec.tv_sec) * 1000000000 + int64_t(s.st_mtimespec.tv_nsec);
#else
	stamp.written = int64_t(s.st_mtim.tv_sec) * 1000000000 + int64_t(s.st_mtim.tv_nsec);
#endif
	stamp.size = int64_t(s.st_size);
	return stamp;
}

// True when the file's bytes are on the disk.
inline bool sync_file(const std::string &path) {
	int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC);
	if (fd < 0) return false;
	bool ok = fsync(fd) == 0;
	close(fd);
	return ok;
}

// The folder a file is in learns of a new name only when it is synced itself.
inline void sync_folder_of(const std::string &path) {
	size_t slash = path.rfind('/');
	std::string folder = slash == std::string::npos ? "." : slash == 0 ? "/" : path.substr(0, slash);
	int fd = open(folder.c_str(), O_RDONLY | O_CLOEXEC);
	if (fd < 0) return;
	fsync(fd);
	close(fd);
}

// Copies a file to another name in such a way that the copy is whole or is what it was before:
// written under a name of its own, made certain, and only then given its name. False when
// there is nothing to copy (no file, or an empty one) or the copy could not be written; a
// copy that was there before is left as it is then.
inline bool keep_copy(const std::string &from, const std::string &to) {
	const std::string unfinished = to + ".part";
	int in = open(from.c_str(), O_RDONLY | O_CLOEXEC);
	if (in < 0) return false;
	int out = open(unfinished.c_str(), O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
	if (out < 0) {
		close(in);
		return false;
	}
	bool ok = true;
	int64_t total = 0;
	char buffer[1 << 16];
	while (ok) {
		ssize_t got = read(in, buffer, sizeof buffer);
		if (got == 0) break;
		if (got < 0) {
			if (errno == EINTR) continue;
			ok = false;
			break;
		}
		for (ssize_t done = 0; done < got;) {
			ssize_t put = write(out, buffer + done, size_t(got - done));
			if (put < 0) {
				if (errno == EINTR) continue;
				ok = false;
				break;
			}
			done += put;
		}
		total += got;
	}
	close(in);
	if (total == 0) ok = false;
	if (ok && fsync(out) != 0) ok = false;
	if (close(out) != 0) ok = false;
	if (ok && rename(unfinished.c_str(), to.c_str()) != 0) ok = false;
	if (!ok) {
		unlink(unfinished.c_str());
		return false;
	}
	sync_folder_of(to);
	return true;
}

}  // namespace ore
