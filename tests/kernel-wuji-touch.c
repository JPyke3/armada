// SPDX-License-Identifier: GPL-2.0-only
#include <assert.h>
#include "wuji-gt9976n-thp.h"

static void put16(u8 *p, unsigned int value)
{
	p[0] = value;
	p[1] = value >> 8;
}

static void checksum(u8 *frame)
{
	u32 sum = 0;
	for (int i = 0; i < WUJI_FRAME_SIZE - 4; i += 2)
		sum += thp_le16(frame + i);
	put16(frame + WUJI_FRAME_SIZE - 4, sum);
	put16(frame + WUJI_FRAME_SIZE - 2, sum >> 16);
}

static void contact(u8 *grid, int tx, int rx)
{
	for (int row = tx - 1; row <= tx + 1; row++)
		for (int col = rx - 1; col <= rx + 1; col++)
			put16(grid + 2 * (row * WUJI_RX + col),
			      row == tx && col == rx ? -500 : -180);
}

int main(void)
{
	static const int sizes[] = { 34, 136, 2488, 170, 400, 124, 28 };
	static const int types[] = { 1, 2, 10, 20, 30, 40, 52 };
	struct wuji_thp state = {0};
	struct wuji_finger fingers[WUJI_SLOTS];
	u8 frame[WUJI_FRAME_SIZE] = {0x80};
	u8 *grid = frame + THP_FRAME_HEAD + sizes[0] + sizes[1] + 12;
	int off = THP_FRAME_HEAD;

	put16(frame + 3, WUJI_FRAME_SIZE);
	frame[10] = 7;
	put16(frame + 14, frame[0] + frame[3] + frame[4] + frame[10]);
	for (int i = 0; i < 7; i++) {
		put16(frame + off, sizes[i]);
		put16(frame + off + 2, types[i]);
		off += sizes[i];
	}
	checksum(frame);
	for (int i = 0; i < 40; i++)
		assert(wuji_thp_decode(&state, frame, sizeof(frame), fingers) == 0);

	contact(grid, 6, 9);
	contact(grid, 21, 35);
	assert(wuji_thp_decode(&state, frame, sizeof(frame), fingers) < 0);
	checksum(frame);
	assert(wuji_thp_decode(&state, frame, sizeof(frame) - 1, fingers) < 0);
	assert(wuji_thp_decode(&state, frame, sizeof(frame), fingers) == 0);
	assert(wuji_thp_decode(&state, frame, sizeof(frame), fingers) == 2);
	assert(state.output_slot[0] != state.output_slot[1]);
	int left = fingers[0].x < fingers[1].x ? 0 : 1;
	assert(fingers[left].x < WUJI_X_MAX / 2 && fingers[left].y < WUJI_Y_MAX / 2);
	assert(fingers[1 - left].x > WUJI_X_MAX / 2 && fingers[1 - left].y > WUJI_Y_MAX / 2);

	memset(grid, 0, WUJI_NODES * 2);
	checksum(frame);
	assert(wuji_thp_decode(&state, frame, sizeof(frame), fingers) == 0);
	return 0;
}
