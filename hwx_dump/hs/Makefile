# Haskell port of hwx_parsing.  Needs only GHC and its boot packages
# (base, bytestring, containers, text).
GHC      ?= ghc
OUT      ?= build
TARGET   ?= hwx_dump_hs

all: $(TARGET)

$(TARGET): Main.hs Hwx/*.hs Hwx/Print/*.hs HwxNames.hs
	$(GHC) -O1 -Wall -Wno-name-shadowing -i. -outputdir $(OUT) -o $@ Main.hs

check: $(TARGET)
	../tools/check_parity_hs.sh

clean:
	rm -rf $(OUT) $(TARGET)

.PHONY: all check clean
