# The mining kit's own checks, which need no game files, no engine and no Apple
# system: dictionaries and the import, Yomitan's inflection tests, the kit's
# calls against a made-up AnkiConnect and audio source, and the Anki apps.
# Needs a C++17 compiler and the headers of SQLite and zlib (Debian:
# libsqlite3-dev zlib1g-dev; a Mac has them).
#
#   make -C kit tests
#   build/kit/dict_test kit && build/kit/kit_test kit
#   build/kit/anki_app_test && build/kit/anki_target_test kit
#   build/kit/save_keep_test   (the copy kept beside the auto save: app/Sources/Native/save_keep.h)
#   node --test kit/tests/page/*.test.mjs

BUILD    := ../build/kit
CXX      ?= c++
CXXFLAGS := -std=c++17 -O2 -g -w -Isrc -Ithird_party -Itests -I../app/Sources/Native
LIBS     := -lsqlite3 -lz -lpthread

# The kit, its C interface and the checks' own host. The game's side of the C interface
# (ore_api.h, in the app) is only a header here.
SRCS := $(wildcard src/dict/*.cpp) $(wildcard src/mining/*.cpp) $(wildcard src/util/*.cpp) src/api/ore_kit.cpp tests/test_host.cpp
OBJS := $(SRCS:%.cpp=$(BUILD)/obj/%.o)
TESTS := dict_test kit_test anki_app_test anki_target_test save_keep_test

tests: $(TESTS:%=$(BUILD)/%)

$(BUILD)/obj/%.o: %.cpp
	@mkdir -p $(dir $@)
	$(CXX) $(CXXFLAGS) -MMD -MP -c $< -o $@

$(BUILD)/libkit.a: $(OBJS)
	@mkdir -p $(dir $@)
	rm -f $@
	ar rcs $@ $^

$(BUILD)/%: tests/%.cpp $(BUILD)/libkit.a
	$(CXX) $(CXXFLAGS) $^ $(LIBS) -o $@

clean:
	rm -rf $(BUILD)

-include $(OBJS:.o=.d)
.PHONY: tests clean
