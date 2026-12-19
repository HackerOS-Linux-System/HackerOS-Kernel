# Buduje hkwren - host Wren uzywany przez build.wren (zadnych zaleznosci poza gcc/make).
CC      ?= gcc
CFLAGS  ?= -O2 -std=c99 -w
WREN    := ../../third_party/wren
OUT     := ../../bin/hkwren
SRCS    := hkwren.c $(wildcard $(WREN)/vm/*.c) $(wildcard $(WREN)/optional/*.c)

all: $(OUT)

$(OUT): $(SRCS)
	@mkdir -p $(dir $(OUT))
	$(CC) $(CFLAGS) -D_GNU_SOURCE -I$(WREN)/include -I$(WREN)/vm -I$(WREN)/optional -o $@ $(SRCS) -lm

clean:
	rm -f $(OUT)

.PHONY: all clean
