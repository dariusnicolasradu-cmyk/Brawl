# BrawlMod — builds an injectable arm64 dylib for sideloaded Brawl Stars.
# Requires: macOS + Xcode command line tools (xcrun), and Dobby prebuilt.
# Place Dobby's header + static lib in libs/:  libs/dobby.h  libs/libdobby.a
# (Build Dobby: https://github.com/jmpews/Dobby  -> arm64 iphoneos static.)

SDK     := $(shell xcrun --sdk iphoneos --show-sdk-path)
CLANG   := $(shell xcrun --sdk iphoneos -f clang)++
ARCH    := -arch arm64
MIN     := -miphoneos-version-min=14.0

SRCDIR  := src
OBJDIR  := build
OUT     := BrawlMod.dylib

SRCS    := $(SRCDIR)/entry.mm $(SRCDIR)/Hooks.mm $(SRCDIR)/Features.mm $(SRCDIR)/Overlay.mm
OBJS    := $(patsubst $(SRCDIR)/%.mm,$(OBJDIR)/%.o,$(SRCS))

CXXFLAGS := $(ARCH) -isysroot $(SDK) $(MIN) -std=c++17 -fobjc-arc \
            -fvisibility=hidden -O2 -Ilibs -I$(SRCDIR)

LDFLAGS  := $(ARCH) -isysroot $(SDK) $(MIN) -dynamiclib \
            -install_name @executable_path/$(OUT) \
            -Llibs -ldobby \
            -framework UIKit -framework Foundation -framework QuartzCore \
            -framework CoreGraphics

all: $(OUT)

$(OBJDIR)/%.o: $(SRCDIR)/%.mm | $(OBJDIR)
	$(CLANG) $(CXXFLAGS) -c $< -o $@

$(OUT): $(OBJS)
	$(CLANG) $(LDFLAGS) $(OBJS) -o $(OUT)
	@echo "built $(OUT)  ->  inject with tools/inject.sh or Sideloadly"

$(OBJDIR):
	@mkdir -p $(OBJDIR)

clean:
	@rm -rf $(OBJDIR) $(OUT)

.PHONY: all clean
