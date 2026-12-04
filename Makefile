CC ?= clang
CFLAGS = -std=c11 -Wall -Wextra -Werror -O2
TARGET = c_game_sim
SRCS = src/main.c src/world.c src/agent.c src/report.c

all: $(TARGET)

$(TARGET): $(SRCS)
	$(CC) $(CFLAGS) -o $(TARGET) $(SRCS)

run: $(TARGET)
	./$(TARGET)

clean:
	rm -f $(TARGET) sim_report.txt

.PHONY: all run clean
