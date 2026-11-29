ASM = nasm
ASMFLAGS = -f elf64
LD = ld

TARGET = tetris
OBJECTS = main.o

.PHONY: all run clean

all: $(TARGET)

$(TARGET): $(OBJECTS)
	$(LD) $(OBJECTS) -o $(TARGET)

%.o: %.asm
	      $(ASM) $(ASMFLAGS) $< -o $@

run: $(TARGET)
	./$(TARGET)

clean:
	rm -f $(OBJECTS) $(TARGET)

