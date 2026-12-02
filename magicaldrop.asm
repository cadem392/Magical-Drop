################# CSC258 Assembly Final Project ###################
# This file contains our implementation of Magical Drop.
#
# Student 1: Cade McNelly, 1011958419
# Student 2: Jay Bharat Mehta, 1011744230
#
# We assert that the code submitted here is entirely our own
# creation, and will indicate otherwise when it is not.
#
######################## Bitmap Display Configuration ########################
# - Unit width in pixels:       1
# - Unit height in pixels:      1
# - Display width in pixels:    256
# - Display height in pixels:   256
# - Base Address for Display:   0x10008000 ($gp)
##############################################################################

######################## Implemented Game Features ###########################
# Easy Features:
# E1 - Automatic row advancement using a timer.
# E2 - Progressive increase in row advancement speed.
# E3 - Easy, Medium and Hard difficulty selection.
# E4 - Game-over screen with retry.
# E6 - Pause and resume functionality.
#
# Hard Features:
# H2 - Horizontal and vertical flood-fill matching.
# H6 - Animated aiming guide on the player's current column.
# H9 - Bubble burst, falling bubble and pulsing staff animations.
##############################################################################

##############################################################################
# 01 | Constants and coordinate conventions
##############################################################################
# Board coordinates are zero-based and exclude the border. Frame and player
# coordinates are logical screen cells. draw_unit scales those cells to bitmap units.
# The bitmap stride is 256 addressable units. The 9 x 16 frame at scale 16 occupies
# 144 x 256 units. Match the simulator's stride and base address to these constants.

.eqv PLAYFIELD_COLS  7                  # Board width in logical cells.
.eqv PLAYFIELD_ROWS  14                 # Board height in logical cells.

.eqv FRAME_COLS 9                       # Frame width, including both side borders.
.eqv FRAME_ROWS 16                      # Frame height, including top and bottom borders.

.eqv BITMAP_SIZE_UNITS 256               # Addressable bitmap units per row.
.eqv CELL_SCALE 16                       # Draw each logical cell as a 16 x 16 bitmap block.

# Colour IDs are palette indices. The board uses CELL_EMPTY and the four bubble colours.
.eqv CELL_EMPTY      0
.eqv CELL_RED        1
.eqv CELL_GREEN      2
.eqv CELL_BLUE       3
.eqv CELL_YELLOW     4
.eqv CELL_FRAME      5
.eqv CELL_PLAYER     6

# ASCII codes for the game controls.
.eqv KEY_A           0x61
.eqv KEY_D           0x64
.eqv KEY_S           0x73
.eqv KEY_W           0x77
.eqv KEY_Q           0x71
.eqv KEY_P           0x70
.eqv KEY_R           0x72
.eqv KEY_1           0x31
.eqv KEY_2           0x32
.eqv KEY_3           0x33

# Byte offsets into player_state.
.eqv PLAYER_COL_OFFSET          0
.eqv PLAYER_SCORE_OFFSET        4
.eqv PLAYER_HELD_COLOUR_OFFSET  8
.eqv PLAYER_HELD_COUNT_OFFSET   12
.eqv PLAYER_STATE_SIZE          16

.eqv PLAYER_ROW                 14      # Player's logical screen row, inside the bottom border.
.eqv PLAYER_START_COL            3      # Centre of the seven-column board.
.eqv WAVE_EASY_INTERVAL_MS      7000    # Initial interval on Easy difficulty.
.eqv WAVE_INTERVAL_MS           5000    # Initial interval on Medium difficulty.
.eqv WAVE_HARD_INTERVAL_MS      3500    # Initial interval on Hard difficulty.
.eqv WAVE_SPEED_STEP_MS          250    # Reduce the interval after each completed wave.
.eqv WAVE_MIN_INTERVAL_MS        2000   # Fastest permitted row advancement interval.
.eqv BUBBLE_FALL_MS              200    # Time falling before the burst starts.
.eqv BUBBLE_POP_FRAME_MS         75     # Time per burst animation frame.
.eqv BOARD_CELLS                 98
.eqv BOARD_BOTTOM_Y             240    # First bitmap row of the bottom frame.
.eqv BUBBLE_EFFECT_CAPACITY      196    # Room for two full boards of active effects.
.eqv HELD_DISPLAY_COLS          7      # Columns between the right frame edge and bitmap edge.
.eqv AIM_DOT_STEP               8      # Bitmap rows between aiming dots.
.eqv AIM_LAST_DOT_Y             218    # Stop a few pixels above the wizard's row.
.eqv AIM_EMPTY_TINT             0x00B8B8B8
.eqv AIM_FLASH_MS               500    # Time between aiming guide visibility changes.
.eqv STAFF_PULSE_MS             250    # Time between staff brightness changes.

##############################################################################
# 02 | Data layout
##############################################################################
# Device addresses and the RGB palette come first, followed by mutable state.

    .data
    .space 229376
    .align 2                            # Align the following words to a 4-byte boundary.
ADDR_DSPL:
    .word 0x10008000                    # First word of the bitmap framebuffer.

ADDR_KBRD:
    .word 0xffff0000                    # Keyboard status at +0, character data at +4.

# Palette words are indexed by colour ID and encoded as 0x00RRGGBB.
bubble_palette:
    .word 0x00000000                    # CELL_EMPTY: black.
    .word 0x00ff0000                    # CELL_RED.
    .word 0x0000ff00                    # CELL_GREEN.
    .word 0x000000ff                    # CELL_BLUE.
    .word 0x00ffff00                    # CELL_YELLOW.
    .word 0x00777777                    # CELL_FRAME: grey.
    .word 0x00ff00ba                    # CELL_PLAYER: pink.

# -----------------------------------------------------------------------------
# 16 x 16 sprite art
# Sprite arrays contain 256 palette indices in row-major order. Read with lbu.
# Skip index 0 for transparency. Each palette entry is a 0x00RRGGBB word.
# -----------------------------------------------------------------------------

    .align 2
art_bubble_palette_table:
    .word 0, art_bubble_red_pal, art_bubble_green_pal
    .word art_bubble_blue_pal, art_bubble_yellow_pal

# Ember
art_bubble_red_pal:
    .word 0x00000000, 0x00EB8084, 0x00EA7F83, 0x00E87E83, 0x00E77D82, 0x00E57D81
    .word 0x00DB6572, 0x00DA6472, 0x00D86371, 0x00ED8185, 0x00FE8A87, 0x00EE626D
    .word 0x00CB546A, 0x00CA5469, 0x00FFB6A3, 0x00DC4962, 0x00B44A63, 0x00FFF4DA
    .word 0x00C55168, 0x00B04862, 0x00EE626D, 0x00AE4761, 0x00F9936B, 0x00EE626D
    .word 0x00EE626D, 0x00EE626D, 0x00B83A58, 0x00AD4660, 0x00F9936B, 0x00FFF4BA
    .word 0x00F9936B, 0x00EE626D, 0x00DC4962, 0x00AC4660, 0x00DC6673, 0x00F16F6C
    .word 0x00F9936B, 0x00EE626D, 0x00F38A67, 0x00DC4962, 0x00AA455F, 0x00EE626D
    .word 0x00FFF4BA, 0x00F38A67, 0x00FFF4BA, 0x00E25A63, 0x00A8445F, 0x00F16F6C
    .word 0x00FFF4BA, 0x00FFF4BA, 0x00E25A63, 0x00FFF4BA, 0x00FFF4BA, 0x00C44E5B
    .word 0x00C8557B, 0x00A7435E, 0x00CE556B, 0x00F38A67, 0x00FFF4BA, 0x00FFF4BA
    .word 0x00C44E5B, 0x00DA5C80, 0x008E2D54, 0x00A5425D, 0x00F38A67, 0x00F38A67
    .word 0x00F29172, 0x00913C5B, 0x00B74B64, 0x00903B5B, 0x00B24962

# Verdant
art_bubble_green_pal:
    .word 0x00000000, 0x0065CD98, 0x0064CB98, 0x0063CA97, 0x0063C996, 0x0062C795
    .word 0x0048B286, 0x0047B185, 0x0047AF84, 0x0066CE99, 0x0070DDA0, 0x0043BA86
    .word 0x00349C7B, 0x00349B7A, 0x00ADF0AE, 0x00249B78, 0x002E896F, 0x00ECFFE4
    .word 0x00329778, 0x002C866D, 0x0054C27F, 0x002C846C, 0x0054C27F, 0x0054C27F
    .word 0x00E9FFAF, 0x0083D96B, 0x001B7F67, 0x002B836B, 0x0054C27F, 0x00E9FFAF
    .word 0x00E9FFAF, 0x00E9FFAF, 0x0079CE66, 0x002B826B, 0x0048B386, 0x0054C27F
    .word 0x00E9FFAF, 0x0083D96B, 0x00E9FFAF, 0x0079CE66, 0x002A816A, 0x0054C27F
    .word 0x0083D96B, 0x0079CE66, 0x00E9FFAF, 0x003AA873, 0x00297F69, 0x0054C27F
    .word 0x00E9FFAF, 0x0083D96B, 0x00E9FFAF, 0x003AA873, 0x00249B78, 0x001B7F67
    .word 0x0031A794, 0x00297D68, 0x00359E7C, 0x003AA873, 0x00E9FFAF, 0x00249B78
    .word 0x001B7F67, 0x0035B59C, 0x00196257, 0x00287C68, 0x003AA873, 0x00249B78
    .word 0x0035B59C, 0x00276E60, 0x002F8B71, 0x00276D5F, 0x002E886F


# Tide
art_bubble_blue_pal:
    .word 0x00000000, 0x006CA7E3, 0x006CA5E1, 0x006BA4E0, 0x006AA3DF, 0x006AA2DE
    .word 0x005B8ED1, 0x005A8CD0, 0x00598CCF, 0x006DA8E4, 0x0071AEF0, 0x00588CDB
    .word 0x004B79C1, 0x004B78C0, 0x009CD8F9, 0x00416EC6, 0x00456BB2, 0x00ECFBFF
    .word 0x004975BD, 0x004368AF, 0x00588CDB, 0x004267AE, 0x007AC9EB, 0x007AC9EB
    .word 0x007AC9EB, 0x00588CDB, 0x00385AB0, 0x004166AD, 0x007AC9EB, 0x00D8FEF7
    .word 0x00D8FEF7, 0x00D8FEF7, 0x004E83CE, 0x004165AB, 0x005B8FD2, 0x007AC9EB
    .word 0x00D8FEF7, 0x00619CDF, 0x004E83CE, 0x00416EC6, 0x004064AA, 0x00619CDF
    .word 0x00619CDF, 0x0072BFE3, 0x004E83CE, 0x00416EC6, 0x003F63A9, 0x00588CDB
    .word 0x007AC9EB, 0x00D8FEF7, 0x0072BFE3, 0x00D8FEF7, 0x004E83CE, 0x00385AB0
    .word 0x00587BD1, 0x003F62A7, 0x004D7BC3, 0x004E83CE, 0x00D8FEF7, 0x00D8FEF7
    .word 0x006FB8DC, 0x005C85DC, 0x002B478A, 0x003E61A6, 0x0072BFE3, 0x0072BFE3
    .word 0x007CC7EB, 0x00375894, 0x00466DB4, 0x00375693, 0x00446AB1

# Dawn
art_bubble_yellow_pal:
    .word 0x00000000, 0x00F2BF64, 0x00F1BD63, 0x00F0BC63, 0x00EFBB62, 0x00EEBA62
    .word 0x00E3A54E, 0x00E2A44E, 0x00E1A34D, 0x00F3BF65, 0x00FFCA65, 0x00EFA844
    .word 0x00D19748, 0x00D09648, 0x00FFDE86, 0x00D6963D, 0x00BC8443, 0x00FFF8DD
    .word 0x00CD9246, 0x00B88041, 0x00EFA844, 0x00B77F41, 0x00F9CE7B, 0x00EFA844
    .word 0x00EFA844, 0x00EFA844, 0x00B47836, 0x00B67E40, 0x00F2B252, 0x00FFFFCF
    .word 0x00F2B252, 0x00EFA844, 0x00D6963D, 0x00B57D40, 0x00E5A64F, 0x00F2B252
    .word 0x00FFFFCF, 0x00FFFFCF, 0x00DDA34D, 0x00D6963D, 0x00B47C3F, 0x00F9CE7B
    .word 0x00FFFFCF, 0x00FFFFCF, 0x00FFFFCF, 0x00F1C779, 0x00B27B3E, 0x00EFA844
    .word 0x00F2B252, 0x00FFFFCF, 0x00FFFFCF, 0x00DDA34D, 0x00D6963D, 0x00B47836
    .word 0x00CE8A59, 0x00B17A3D, 0x00D39949, 0x00D6963D, 0x00DDA34D, 0x00D6963D
    .word 0x00B47836, 0x00DF995C, 0x0095603B, 0x00B0793D, 0x00F1C779, 0x00D6963D
    .word 0x00DF995C, 0x00A16D3F, 0x00BE8644, 0x00A06C3E, 0x00BB8242

art_bubble_pixels:
    .byte 0, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 0, 0, 0, 0
    .byte 0, 0, 9, 1, 10, 10, 10, 10, 10, 11, 11, 11, 12, 13, 0, 0
    .byte 0, 9, 10, 10, 10, 10, 14, 14, 10, 10, 11, 11, 11, 15, 16, 0
    .byte 0, 1, 10, 10, 14, 17, 17, 14, 10, 11, 11, 11, 11, 15, 18, 0
    .byte 1, 10, 10, 14, 17, 17, 17, 14, 10, 11, 11, 11, 11, 15, 15, 19
    .byte 2, 10, 10, 14, 17, 17, 14, 10, 11, 11, 20, 11, 15, 15, 15, 21
    .byte 3, 10, 10, 14, 17, 14, 10, 10, 22, 23, 24, 25, 15, 15, 26, 27
    .byte 4, 10, 10, 14, 14, 10, 11, 28, 29, 30, 31, 32, 15, 15, 26, 33
    .byte 34, 11, 10, 10, 11, 11, 35, 29, 36, 37, 38, 39, 15, 15, 26, 40
    .byte 6, 11, 11, 11, 11, 41, 36, 29, 42, 43, 44, 45, 15, 26, 26, 46
    .byte 7, 11, 11, 11, 11, 47, 48, 49, 43, 50, 51, 52, 53, 54, 26, 55
    .byte 56, 11, 11, 11, 11, 11, 57, 58, 29, 51, 59, 60, 61, 26, 62, 63
    .byte 0, 12, 15, 15, 15, 15, 39, 57, 64, 65, 66, 61, 26, 62, 67, 0
    .byte 0, 68, 15, 15, 15, 15, 15, 15, 26, 26, 26, 26, 62, 62, 69, 0
    .byte 0, 0, 16, 70, 26, 26, 26, 26, 26, 26, 62, 62, 67, 69, 0, 0
    .byte 0, 0, 0, 0, 19, 21, 27, 33, 40, 46, 55, 63, 0, 0, 0, 0

art_player_pal:
    .word 0x00000000, 0x00251934, 0x0046315F, 0x007256A5, 0x00AE91D7, 0x00CA8D51
    .word 0x00B47760, 0x00F7BF8B, 0x004C396A, 0x00FFECC7, 0x0094E4D0, 0x00FFD080
    .word 0x00804E3C, 0x00595B9D, 0x00CFB3EA, 0x00FFDBA9

art_player_pixels:
    .byte  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  1, 11,  0,  0,  0,  0
    .byte  0,  0,  0,  0,  0,  0,  0,  0,  0,  1,  9,  5,  0,  0,  0,  0
    .byte  0,  0,  0,  0,  0,  0,  0,  0,  1,  5, 11, 12,  1,  0,  0,  0
    .byte  0,  0,  0,  0,  0,  0,  0,  1,  5,  3,  5,  5,  1,  0,  0,  0
    .byte  0,  0,  0,  0,  0,  1,  1, 14, 14,  3,  5,  1,  0,  0,  0,  0
    .byte  0,  0,  0,  1,  1,  1,  4,  4,  3,  3,  3,  1,  1,  1,  0,  0
    .byte  0,  1,  1,  4,  4,  3,  3,  5, 11,  5,  4,  4,  1,  1,  1,  0
    .byte  1,  1,  4,  4,  3,  3, 11,  9, 11,  5, 14,  3,  3,  1,  1,  1
    .byte  0,  0,  0,  1,  1,  6,  6, 15,  7, 15,  7,  3,  1,  0, 10,  0
    .byte  0,  0,  0,  1,  6,  7,  1,  7,  1,  7,  6,  1,  1, 10,  9, 10
    .byte  0,  0,  0,  1,  1,  6,  7,  6,  7,  7,  1,  1,  0,  0, 10,  1
    .byte  0,  1,  1,  3,  4, 12, 11,  5, 11,  1,  3,  1,  1,  1, 11,  1
    .byte  1,  1,  4,  7,  4,  3,  3,  5,  9,  4,  3,  7,  4,  1, 12,  1
    .byte  1,  7,  7,  4,  3,  3,  4, 11,  5,  3,  4,  4,  7,  7,  5,  1
    .byte  1,  1,  5, 13,  4,  3,  3,  1,  2,  3,  3,  4,  5,  1, 12,  1
    .byte  0,  1,  1,  8,  5,  8,  1,  0,  0,  1,  8,  5,  8,  1,  5,  1

art_frame_pal:
    .word 0x00000000, 0x0037243B, 0x00573225, 0x0082492F
    .word 0x00AD622F, 0x00D28B42, 0x00F0B758, 0x00FFD882
    .word 0x00FFF0AF, 0x00CA7738, 0x00EEA24A, 0x00603E7C
    .word 0x009B72C2, 0x00E7C8FF

# Straight rail, left to right.
art_frame_horizontal:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
    .byte 3, 3, 3, 3, 3, 3, 3, 7, 7, 3, 3, 3, 3, 3, 3, 3
    .byte 5, 6, 6, 3, 3, 7, 7, 8, 8, 7, 7, 3, 3, 6, 6, 5
    .byte 7, 7, 7, 6, 7, 8, 8, 6, 6, 8, 8, 7, 6, 7, 7, 7
    .byte 3, 9, 7, 7, 8, 6, 4, 4, 4, 4, 6, 6, 7, 10, 9, 3
    .byte 3, 7, 8, 8, 6, 4, 6, 6, 6, 6, 7, 7, 10, 9, 7, 3
    .byte 7, 8, 6, 4, 9, 10, 7, 7, 7, 7, 10, 9, 4, 6, 8, 7
    .byte 5, 6, 4, 3, 3, 9, 10, 10, 10, 10, 9, 3, 3, 4, 6, 5
    .byte 3, 3, 3, 3, 3, 3, 3, 9, 9, 3, 3, 3, 3, 3, 3, 3
    .byte 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

# Straight rail, top to bottom.
art_frame_vertical:
    .byte 0, 0, 0, 1, 3, 5, 7, 3, 3, 7, 5, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 6, 8, 7, 9, 7, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 4, 6, 8, 7, 7, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 3, 4, 8, 7, 6, 3, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 3, 9, 6, 8, 7, 3, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 9, 10, 4, 6, 8, 7, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 10, 7, 6, 4, 8, 7, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 9, 10, 7, 6, 4, 6, 8, 7, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 9, 10, 7, 6, 4, 6, 8, 7, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 10, 7, 6, 4, 8, 7, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 9, 10, 7, 6, 8, 7, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 3, 9, 7, 6, 7, 3, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 3, 4, 10, 7, 6, 3, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 4, 6, 9, 10, 7, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 6, 8, 7, 9, 7, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 5, 7, 3, 3, 7, 5, 3, 1, 0, 0, 0

# Top-left corner connects right and down.
art_frame_corner_tl:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 6, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1
    .byte 0, 0, 0, 1, 7, 6, 1, 0, 0, 0, 1, 4, 4, 3, 3, 3
    .byte 0, 0, 1, 6, 7, 13, 7, 4, 1, 4, 3, 3, 3, 6, 6, 5
    .byte 0, 0, 0, 1, 6, 12, 11, 5, 7, 7, 7, 7, 6, 7, 7, 7
    .byte 0, 0, 0, 0, 2, 5, 7, 4, 7, 8, 8, 8, 6, 7, 9, 3
    .byte 0, 0, 0, 0, 0, 3, 5, 7, 8, 6, 4, 4, 7, 9, 7, 3
    .byte 0, 0, 0, 0, 0, 4, 3, 7, 8, 4, 3, 6, 7, 6, 8, 7
    .byte 0, 0, 0, 0, 1, 3, 3, 7, 8, 4, 6, 7, 10, 3, 6, 5
    .byte 0, 0, 0, 0, 4, 6, 6, 7, 7, 6, 10, 10, 10, 3, 3, 3
    .byte 0, 0, 0, 0, 6, 6, 7, 10, 7, 8, 4, 3, 2, 1, 1, 1
    .byte 0, 0, 0, 1, 6, 7, 10, 9, 7, 8, 6, 4, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 6, 7, 9, 7, 8, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 5, 7, 3, 3, 7, 5, 3, 1, 0, 0, 0

# Top-right corner connects left and down.
art_frame_corner_tr:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0
    .byte 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 6, 1, 0, 0, 0, 0
    .byte 3, 3, 6, 6, 4, 1, 0, 0, 2, 6, 7, 7, 6, 1, 0, 0
    .byte 5, 6, 7, 6, 6, 3, 4, 3, 5, 12, 13, 6, 1, 0, 0, 0
    .byte 7, 7, 10, 7, 6, 3, 3, 5, 7, 11, 7, 1, 0, 0, 0, 0
    .byte 3, 9, 9, 10, 7, 7, 7, 7, 4, 5, 4, 0, 0, 0, 0, 0
    .byte 3, 7, 7, 7, 7, 8, 8, 8, 7, 7, 1, 0, 0, 0, 0, 0
    .byte 7, 8, 8, 8, 6, 4, 4, 6, 8, 7, 4, 0, 0, 0, 0, 0
    .byte 5, 6, 6, 4, 10, 6, 3, 4, 8, 7, 3, 1, 0, 0, 0, 0
    .byte 3, 3, 4, 3, 10, 7, 6, 4, 8, 7, 3, 4, 0, 0, 0, 0
    .byte 1, 1, 1, 2, 10, 10, 7, 7, 6, 6, 3, 4, 0, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 3, 6, 9, 7, 7, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 6, 8, 7, 9, 7, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 5, 7, 3, 3, 7, 5, 3, 1, 0, 0, 0

# Bottom-right corner connects left and up.
art_frame_corner_br:
    .byte 0, 0, 0, 1, 3, 5, 7, 3, 3, 7, 5, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 6, 8, 7, 9, 7, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 4, 6, 8, 7, 9, 10, 7, 6, 1, 0, 0, 0
    .byte 1, 1, 1, 2, 3, 4, 8, 7, 10, 7, 6, 6, 0, 0, 0, 0
    .byte 3, 3, 3, 10, 10, 10, 6, 7, 7, 6, 6, 4, 0, 0, 0, 0
    .byte 5, 6, 3, 10, 7, 6, 4, 8, 7, 3, 3, 1, 0, 0, 0, 0
    .byte 7, 8, 6, 7, 6, 3, 4, 8, 7, 3, 4, 0, 0, 0, 0, 0
    .byte 3, 7, 9, 7, 4, 4, 6, 8, 7, 5, 3, 0, 0, 0, 0, 0
    .byte 3, 9, 7, 6, 8, 8, 8, 7, 4, 7, 5, 2, 0, 0, 0, 0
    .byte 7, 7, 7, 6, 7, 7, 7, 7, 5, 11, 12, 6, 1, 0, 0, 0
    .byte 5, 6, 6, 3, 3, 3, 4, 1, 4, 7, 13, 7, 6, 1, 0, 0
    .byte 3, 3, 3, 4, 4, 1, 0, 0, 0, 1, 6, 7, 1, 0, 0, 0
    .byte 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 6, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

# Bottom-left corner connects right and up.
art_frame_corner_bl:
    .byte 0, 0, 0, 1, 3, 5, 7, 3, 3, 7, 5, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 6, 7, 9, 7, 8, 6, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 3, 6, 7, 7, 9, 6, 3, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 0, 4, 3, 6, 6, 7, 7, 10, 10, 2, 1, 1, 1
    .byte 0, 0, 0, 0, 4, 3, 7, 8, 4, 6, 7, 10, 3, 4, 3, 3
    .byte 0, 0, 0, 0, 1, 3, 7, 8, 4, 3, 6, 10, 4, 6, 6, 5
    .byte 0, 0, 0, 0, 0, 4, 7, 8, 6, 4, 4, 6, 8, 8, 8, 7
    .byte 0, 0, 0, 0, 0, 1, 7, 7, 8, 8, 8, 7, 7, 7, 7, 3
    .byte 0, 0, 0, 0, 0, 4, 5, 4, 7, 7, 7, 7, 10, 9, 9, 3
    .byte 0, 0, 0, 0, 1, 7, 11, 7, 5, 3, 3, 6, 7, 10, 7, 7
    .byte 0, 0, 0, 1, 6, 13, 12, 5, 3, 4, 3, 6, 6, 7, 6, 5
    .byte 0, 0, 1, 6, 7, 7, 6, 2, 0, 0, 1, 4, 6, 6, 3, 3
    .byte 0, 0, 0, 0, 1, 6, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1
    .byte 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0


    .align 2

# ----------------------------------------------------------------------------
# Bubble pop frames. Index 0 is transparent, 1–3 are progressively brighter.
bubble_pop_palettes:
    .word 0x00000000, 0x00EE626D, 0x00FFAC9A, 0x00FFF4DA   # Ember
    .word 0x00000000, 0x0043BA86, 0x00A7F0BD, 0x00ECFFE4   # Verdant
    .word 0x00000000, 0x00588CDB, 0x009CD8F9, 0x00ECFBFF   # Tide
    .word 0x00000000, 0x00EFA844, 0x00FFE299, 0x00FFF8DD   # Dawn

# Dimmer versions of the burst palettes for the wizard's pulsing staff.
# Index 0 remains transparent, matching the existing charge overlays.
staff_dim_palettes:
    .word 0x00000000, 0x009C4148, 0x00B8786C, 0x00C9B69E   # Ember
    .word 0x00000000, 0x002D7C59, 0x0074A682, 0x00A4B89E   # Verdant
    .word 0x00000000, 0x003A5D92, 0x006B95AC, 0x00A4B5B8   # Tide
    .word 0x00000000, 0x009F702D, 0x00B29E6B, 0x00C9BBA0   # Dawn

bubble_pop_flash_pixels:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 2, 3, 3, 3, 3, 2, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 2, 3, 3, 3, 0, 0, 3, 3, 3, 1, 0, 0, 0
    .byte 0, 0, 0, 3, 3, 0, 0, 0, 0, 0, 0, 2, 1, 0, 0, 0
    .byte 0, 0, 2, 3, 0, 2, 0, 3, 3, 0, 2, 0, 2, 1, 0, 0
    .byte 0, 0, 3, 3, 0, 0, 2, 3, 3, 2, 0, 0, 2, 1, 0, 0
    .byte 0, 0, 3, 0, 0, 3, 3, 3, 3, 3, 3, 0, 0, 1, 0, 0
    .byte 0, 0, 3, 0, 0, 3, 3, 3, 3, 3, 3, 0, 0, 1, 0, 0
    .byte 0, 0, 3, 3, 0, 0, 2, 3, 3, 2, 0, 0, 2, 1, 0, 0
    .byte 0, 0, 2, 3, 0, 2, 0, 3, 3, 0, 2, 0, 2, 1, 0, 0
    .byte 0, 0, 0, 3, 2, 0, 0, 0, 0, 0, 0, 2, 1, 0, 0, 0
    .byte 0, 0, 0, 1, 1, 2, 2, 0, 0, 2, 2, 1, 1, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

bubble_pop_sparks_pixels:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 3, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 3, 0, 0
    .byte 0, 0, 0, 2, 0, 0, 0, 1, 0, 0, 0, 0, 2, 0, 0, 0
    .byte 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 0
    .byte 0, 3, 2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0
    .byte 0, 0, 0, 2, 0, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0
    .byte 0, 0, 3, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 3, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

# Three consecutive 16 x 16 overlays on the wizard's staff. The original
# wizard art is drawn underneath. These reuse bubble_pop_palettes.
art_staff_charge_frames:
    # One bubble.
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 3, 1
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

    # Two bubbles.
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 3, 2
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 3, 3, 2
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 1
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

    # Three or more bubbles.
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 2, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 2
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 3, 3, 2
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 2, 1
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 2, 1
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 1
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

##############################################################################
# 03 | Player and game state
##############################################################################
# player_state names the base of the four-word record. The field labels also allow
# direct access. State offsets above are byte offsets within this record.

player_state:
player_col:
    .word PLAYER_START_COL

player_score:
    .word 0

held_colour:                            # Alias for player_state + PLAYER_HELD_COLOUR_OFFSET.
    .word CELL_EMPTY                    # One colour ID for the whole held stack.

held_count:
    .word 0                             # Number of held bubbles, initially zero.

# Game-wide timer and flags.
last_wave_time_ms:
    .word 0                             # Low 32 bits of the last wave time in milliseconds.

wave_interval_ms:
    .word WAVE_INTERVAL_MS              # Current interval between new bubble rows.

starting_wave_interval_ms:
    .word WAVE_INTERVAL_MS              # Selected difficulty's interval before acceleration.

points_per_bubble:
    .word 20                            # Easy/Medium/Hard award 10/20/30 points per clear.

last_aim_flash_time_ms:
    .word 0                             # Low 32 bits of the last aim visibility change.

aim_guide_visible:
    .word 1                             # 0 = hidden, 1 = visible.

last_staff_pulse_time_ms:
    .word 0                             # Low 32 bits of the last staff brightness change.

staff_pulse_bright:
    .word 1                             # 0 = dim charge, 1 = bright charge.

pause_start_time_ms:
    .word 0                             # Wall-clock time when the game was paused.

game_over:
    .word 0                             # 0 = running, 1 = a bubble reached the bottom row.

##############################################################################
# 04 | Board storage and match markers
##############################################################################
# Both arrays are row-major: index = row * PLAYFIELD_COLS + column.
# board stores a four-byte colour ID per cell. match_marks stores a one-byte
# flag at the same index (0 = unmarked, 1 = marked). The frame support check
# temporarily uses it for visited cells, then repurposes it for the pop batch.

    .align 2

board:
    .space 392                          # 14 rows x 7 columns x 4 bytes.

match_marks:
    .space 98                           # One byte per board cell, in the same order as board.

effect_dirty_tiles:
    .space 98                           # Tiles touched by the previous effect frame.

ui_number_glyphs:                       # Five 3-bit rows for each digit 0–9.
    .byte 7, 5, 5, 5, 7                 # 0
    .byte 2, 6, 2, 2, 7                 # 1
    .byte 7, 1, 7, 4, 7                 # 2
    .byte 7, 1, 7, 1, 7                 # 3
    .byte 5, 5, 7, 1, 1                 # 4
    .byte 7, 4, 7, 1, 7                 # 5
    .byte 7, 4, 7, 5, 7                 # 6
    .byte 7, 1, 2, 2, 2                 # 7
    .byte 7, 5, 7, 5, 7                 # 8
    .byte 7, 5, 7, 1, 7                 # 9
ui_times_glyph:
    .byte 0, 5, 2, 5, 0                 # ×

score_title_glyphs:
    .byte 7, 4, 7, 1, 7                 # S
    .byte 7, 4, 4, 4, 7                 # C
    .byte 7, 5, 5, 5, 7                 # O
    .byte 6, 5, 6, 5, 5                 # R
    .byte 7, 4, 6, 4, 7                 # E

game_over_title_glyphs:
    .byte 7, 4, 5, 5, 7                 # G
    .byte 2, 5, 7, 5, 5                 # A
    .byte 5, 7, 7, 5, 5                 # M
    .byte 7, 4, 6, 4, 7                 # E
    .byte 0, 0, 0, 0, 0
    .byte 7, 5, 5, 5, 7                 # O
    .byte 5, 5, 5, 5, 2                 # V
    .byte 7, 4, 6, 4, 7                 # E
    .byte 6, 5, 6, 5, 5                 # R

retry_hint_glyphs:
    .byte 6, 5, 6, 5, 5                 # R
    .byte 0, 0, 0, 0, 0
    .byte 6, 5, 6, 5, 5                 # R
    .byte 7, 4, 6, 4, 7                 # E
    .byte 7, 2, 2, 2, 2                 # T
    .byte 6, 5, 6, 5, 5                 # R
    .byte 5, 5, 2, 2, 2                 # Y

quit_hint_glyphs:
    .byte 7, 5, 5, 7, 1                 # Q
    .byte 0, 0, 0, 0, 0
    .byte 7, 5, 5, 7, 1                 # Q
    .byte 5, 5, 5, 5, 7                 # U
    .byte 7, 2, 2, 2, 7                 # I
    .byte 7, 2, 2, 2, 2                 # T

# Six consecutive 3-by-5 glyphs for the pause message.
pause_message_glyphs:
    .byte 6, 5, 6, 4, 4                 # P
    .byte 2, 5, 7, 5, 5                 # A
    .byte 5, 5, 5, 5, 7                 # U
    .byte 7, 4, 7, 1, 7                 # S
    .byte 7, 4, 6, 4, 7                 # E
    .byte 6, 5, 5, 5, 6                 # D

# Glyph sequences for the difficulty selection menu.
difficulty_title_glyphs:
    .byte 6, 5, 5, 5, 6                 # D
    .byte 7, 2, 2, 2, 7                 # I
    .byte 7, 4, 6, 4, 4                 # F
    .byte 7, 4, 6, 4, 4                 # F
    .byte 7, 2, 2, 2, 7                 # I
    .byte 7, 4, 4, 4, 7                 # C
    .byte 5, 5, 5, 5, 7                 # U
    .byte 4, 4, 4, 4, 7                 # L
    .byte 7, 2, 2, 2, 2                 # T
    .byte 5, 5, 2, 2, 2                 # Y

difficulty_easy_glyphs:
    .byte 2, 6, 2, 2, 7                 # 1
    .byte 0, 0, 0, 0, 0                 # Space
    .byte 7, 4, 6, 4, 7                 # E
    .byte 2, 5, 7, 5, 5                 # A
    .byte 7, 4, 7, 1, 7                 # S
    .byte 5, 5, 2, 2, 2                 # Y

difficulty_medium_glyphs:
    .byte 7, 1, 7, 4, 7                 # 2
    .byte 0, 0, 0, 0, 0                 # Space
    .byte 5, 7, 7, 5, 5                 # M
    .byte 7, 4, 6, 4, 7                 # E
    .byte 6, 5, 5, 5, 6                 # D
    .byte 7, 2, 2, 2, 7                 # I
    .byte 5, 5, 5, 5, 7                 # U
    .byte 5, 7, 7, 5, 5                 # M

difficulty_hard_glyphs:
    .byte 7, 1, 7, 1, 7                 # 3
    .byte 0, 0, 0, 0, 0                 # Space
    .byte 5, 5, 7, 5, 5                 # H
    .byte 2, 5, 7, 5, 5                 # A
    .byte 6, 5, 6, 5, 5                 # R
    .byte 6, 5, 5, 5, 6                 # D
    .align 2

last_drawn_held_count:
    .word 0

last_drawn_held_colour:
    .word 0

last_drawn_score:
    .word -1                            # Force the score panel to draw at the start of a round.

bubble_effect_count:
    .word 0

bubble_effects:
    .space 3136                         # 196 records: colour, board index, start time, fall duration.
    .include "observatory-mural-data.asm"

##############################################################################
# 05 | Startup
##############################################################################
# Select the difficulty once, then start a fresh round. Retry enters start_round
# with the original difficulty settings.

    .text
    .globl main

main:
    jal draw_mural                      # Draw mural background
    nop

    jal select_difficulty               # Wait for the player's difficulty choice.
    nop

start_round:
    li    $t0, PLAYER_START_COL
    sw    $t0, player_col
    sw    $zero, player_score
    sw    $zero, held_colour
    sw    $zero, held_count
    sw    $zero, game_over
    sw    $zero, pause_start_time_ms
    sw    $zero, bubble_effect_count    # All old animation records are now inactive.
    sw    $zero, last_drawn_held_count
    sw    $zero, last_drawn_held_colour
    li    $t0, -1
    sw    $t0, last_drawn_score
    li    $t0, 1
    sw    $t0, aim_guide_visible
    sw    $t0, staff_pulse_bright
    lw    $t0, starting_wave_interval_ms
    sw    $t0, wave_interval_ms

    jal initialize_board                # Clear the board and seed its starting rows.
    nop

    jal draw_mural                      # Restore the mural before gameplay starts.
    nop

    jal draw_frame                      # Draw the static border.
    nop

    jal draw_board                      # Draw the current bubble cells inside the border.
    nop

    jal draw_score_panel
    nop

    jal draw_throw_guide                # Preview the landing cell before the first grab.
    nop

    jal draw_player                     # Overlay the player on the board.
    nop

    li $v0, 30                          # Start the timer after the opening scene has drawn.
    syscall
    sw $a0, last_wave_time_ms
    sw $a0, last_aim_flash_time_ms       # Start the aiming animation from the same clock.
    sw $a0, last_staff_pulse_time_ms     # Start the staff animation from the same clock.

    j game_loop                         # Enter the main loop.
    nop

##############################################################################
# 06 | Frame rendering
##############################################################################
# Draw full rows along the top and bottom and just the side edges in between.
# draw_frame takes no arguments and draws through draw_unit.

draw_frame:
    addi $sp, $sp, -16                  # Frame slots save $ra and $s0-$s2 across calls.
    sw   $ra, 12($sp)
    sw   $s0, 8($sp)
    sw   $s1, 4($sp)
    sw   $s2, 0($sp)

    li   $s0, 0                         # $s0 = current logical screen row.
    li   $s1, 0                         # $s1 = column.

frame_row_loop:
    beq $s0, $zero, frame_full_row      # Row 0 is the top border.

    li   $t0, FRAME_ROWS
    addi $t0, $t0, -1                   # $t0 = bottom border row (FRAME_ROWS - 1).

    beq $s0, $t0, frame_full_row        # Fill the bottom border just like the top.

    move $a1, $s0                       # $a1 = current screen row.
    sll  $a1, $a1, 4
    li   $a0, 0                         # $a0 = left border column.
    la   $a2, art_frame_vertical
    la   $a3, art_frame_pal

    jal  draw_sprite
    nop

    move $a1, $s0                       # $a1 = same screen row.
    sll  $a1, $a1, 4
    li   $a0, FRAME_COLS
    addi $a0, $a0, -1                   # $a0 = right border column (FRAME_COLS - 1).
    sll  $a0, $a0, 4
    la   $a2, art_frame_vertical
    la   $a3, art_frame_pal

    jal  draw_sprite
    nop

    j frame_next_row
    nop

frame_full_row:
    sll   $a0, $s1, 4               # Bitmap x = column × 16
    sll   $a1, $s0, 4               # Bitmap y = row × 16
    la    $a2, art_frame_horizontal # Default for middle columns

    beq   $s1, $zero, frame_pick_left
    nop

    li    $t0, FRAME_COLS
    addiu $t0, $t0, -1
    bne   $s1, $t0, frame_draw_tile
    nop

    la    $a2, art_frame_corner_tr
    beq   $s0, $zero, frame_draw_tile
    nop
    la    $a2, art_frame_corner_br
    j     frame_draw_tile
    nop

frame_pick_left:
    la    $a2, art_frame_corner_tl
    beq   $s0, $zero, frame_draw_tile
    nop
    la    $a2, art_frame_corner_bl

frame_draw_tile:
    la    $a3, art_frame_pal
    jal   draw_sprite
    nop

    addiu $s1, $s1, 1
    li    $t0, FRAME_COLS
    blt   $s1, $t0, frame_full_row
    nop

    j     frame_next_row
    nop

frame_next_row:
    li    $s1, 0                        # Reset the full-row column for later use.
    addiu $s0, $s0, 1                   # Advance to the next logical screen row.

    li  $t0, FRAME_ROWS
    blt $s0, $t0, frame_row_loop
    nop

frame_finished:

    lw   $s2, 0($sp)
    lw   $s1, 4($sp)
    lw   $s0, 8($sp)
    lw   $ra, 12($sp)                   # Release the 16-byte frame before returning.
    addi $sp, $sp, 16

    jr $ra
    nop

##############################################################################
# 07 | Board initialization and random rows
##############################################################################
# initialize_board clears the board and match marks, then populates four rows.

initialize_board:
    addiu $sp, $sp, -12                 # Save the return address and two working registers.
    sw $ra, 8($sp)
    sw $s0, 4($sp)
    sw $s1, 0($sp)

    la $s0, board                       # $s0 = cursor over board words.
    li $s1, BOARD_CELLS                 # $s1 = board cells left to clear.
    la $t0, match_marks

clear_board_loop:
    sw $zero, 0($s0)                    # Set the current board cell to CELL_EMPTY.
    sb $zero, 0($t0)
    addiu $t0, $t0, 1
    addiu $s0, $s0, 4                   # Advance by one word (4 bytes).
    addiu $s1, $s1, -1                  # One fewer cell left to clear.

    bgtz $s1, clear_board_loop
    nop

    li $s0, 0                           # Reuse $s0 as the row number, starting at row 0.

initialize_rows_loop:
    move $a0, $s0                       # $a0 = board row to populate.
    jal fill_bubble_row
    nop

    addiu $s0, $s0, 1
    li $t0, 4                           # Seed board rows 0-3.

    blt $s0, $t0, initialize_rows_loop
    nop

    lw $s1, 0($sp)
    lw $s0, 4($sp)
    lw $ra, 8($sp)
    addiu $sp, $sp, 12

    jr $ra
    nop

# fill_bubble_row takes a zero-based board row in $a0.
# $s0 walks its cells and $s1 counts columns left to fill.
fill_bubble_row:

    addiu $sp, $sp, -8                  # Save $s0 and $s1 for this leaf routine.
    sw $s0, 4($sp)
    sw $s1, 0($sp)

    li $t0, PLAYFIELD_COLS              # $t0 = cells per board row.
    mul $t1, $a0, $t0                   # $t1 = cell index of row's first column.
    sll $t1, $t1, 2                     # Convert the cell index to a byte offset (x4).

    la $s0, board
    addu $s0, $s0, $t1                  # $s0 = current board cell address.

    li $s1, PLAYFIELD_COLS              # $s1 = columns left to fill.

fill_bubble_loop:
    li $v0, 42                          # Random integer range syscall.
    li $a0, 0                           # $a0 = random generator ID.
    li $a1, 4                           # $a1 = exclusive upper bound.
    syscall                             # Returns a value in $a0 in the range 0-3.

    addiu $t0, $a0, 1                   # $t0 = bubble colour ID in the range 1-4.

    sw $t0, 0($s0)                      # Write the colour ID to board memory.

    addiu $s0, $s0, 4                   # Advance to the next board word.
    addiu $s1, $s1, -1                  # One fewer column left to fill.

    bgtz $s1, fill_bubble_loop
    nop

    lw $s1, 0($sp)
    lw $s0, 4($sp)
    addiu $sp, $sp, 8

    jr $ra
    nop

##############################################################################
# 08 | Board rendering
##############################################################################
# draw_board walks every board cell, including empty cells. Adding one to
# the logical row and column puts board cell (0, 0) inside the frame.

# Both entries take bitmap x, bitmap y, pixel list, and palette in $a0–$a3.
draw_board_effect_sprite:
    li    $t4, BOARD_BOTTOM_Y
    subu  $t4, $t4, $a1         # Rows left before reaching the bottom frame.
    blez  $t4, draw_sprite_done
    nop
    sltiu $t0, $t4, 16
    bne   $t0, $zero, draw_sprite_bounds
    nop

draw_sprite:
    li    $t4, 16               # Rows to draw.

draw_sprite_bounds:
    li    $t0, BITMAP_SIZE_UNITS
    addiu $t1, $t0, -15         # Exclusive limit for x and y: 241 on 256x256
    sltu  $t2, $a0, $t1
    beq   $t2, $zero, draw_sprite_done
    nop
    sltu  $t2, $a1, $t1
    beq   $t2, $zero, draw_sprite_done
    nop

    # First destination = bitmap base + 4 * (y * bitmap width + x)
    mul   $t1, $a1, $t0
    addu  $t1, $t1, $a0
    sll   $t1, $t1, 2
    lw    $t2, ADDR_DSPL
    addu  $t2, $t2, $t1         # $t2 = left edge of current destination row
    sll   $t0, $t0, 2           # $t0 = bitmap row stride in bytes

    move  $t3, $a2              # Source cursor through the pixel list

draw_sprite_row:
    move  $t5, $t2              # Destination cursor for this row
    li    $t6, 16               # Columns left

draw_sprite_col:
    lbu   $t7, 0($t3)           # Palette index for this pixel
    beq   $t7, $zero, draw_sprite_next_pixel
    nop

    sll   $t8, $t7, 2           # Palette index × 4 bytes
    addu  $t8, $a3, $t8
    lw    $t9, 0($t8)           # Packed RGB colour
    sw    $t9, 0($t5)

draw_sprite_next_pixel:
    addiu $t3, $t3, 1           # Next sprite byte
    addiu $t5, $t5, 4           # Next bitmap word
    addiu $t6, $t6, -1
    bgtz  $t6, draw_sprite_col
    nop

    addu  $t2, $t2, $t0         # Next bitmap row, same x
    addiu $t4, $t4, -1
    bgtz  $t4, draw_sprite_row
    nop

draw_sprite_done:
    jr    $ra
    nop

restore_mural_tile:
    # $a0 = logical screen row, $a1 = logical screen column
    # The caller already accounts for the frame border.
    sll   $t0, $a0, 4          # Bitmap y = row * 16
    sll   $t0, $t0, 8          # y * 256
    sll   $t1, $a1, 4          # Bitmap x = col * 16
    addu  $t0, $t0, $t1        # Pixel index = y * 256 + x

    la    $t1, art_mural_pixels
    addu  $t1, $t1, $t0        # Source byte pointer

    lw    $t2, ADDR_DSPL
    sll   $t0, $t0, 2
    addu  $t2, $t2, $t0        # Destination word pointer

    la    $t3, art_mural_pal
    li    $t4, 16              # Rows left

restore_mural_row:
    li    $t5, 16              # Pixels left in this row

restore_mural_pixel:
    lbu   $t6, 0($t1)          # Index 0 is also a mural colour
    sll   $t6, $t6, 2
    addu  $t6, $t3, $t6
    lw    $t6, 0($t6)
    sw    $t6, 0($t2)

    addiu $t1, $t1, 1
    addiu $t2, $t2, 4
    addiu $t5, $t5, -1
    bgtz  $t5, restore_mural_pixel
    nop

    addiu $t1, $t1, 240        # Skip the other 256 - 16 source pixels
    addiu $t2, $t2, 960        # Same skip in framebuffer bytes
    addiu $t4, $t4, -1
    bgtz  $t4, restore_mural_row
    nop

    jr    $ra
    nop

draw_bubble:
    # $a0 = logical screen row, $a1 = logical screen column
    # $a2 = bubble colour ID (1–4)

    sll   $t0, $a2, 2           # Colour ID × 4 bytes per table entry
    la    $t1, art_bubble_palette_table
    addu  $t1, $t1, $t0
    lw    $a3, 0($t1)           # Address of the selected colour palette

    sll   $t0, $a0, 4           # Save bitmap y before replacing $a0
    sll   $a0, $a1, 4           # Bitmap x = column × 16
    move  $a1, $t0              # Bitmap y = row × 16
    la    $a2, art_bubble_pixels

    j     draw_sprite
    nop

draw_board:
    li    $a0, 1                 # Repaint every tile after input or a wave.
    j     draw_board_tiles
    nop

draw_dirty_board:
    move  $a0, $zero             # An animation tick only repaints previously covered tiles.

draw_board_tiles:
    addiu $sp, $sp, -24
    sw    $ra, 20($sp)
    sw    $s0, 16($sp)
    sw    $s1, 12($sp)
    sw    $s2, 8($sp)
    sw    $s3, 4($sp)
    sw    $s4, 0($sp)

    la    $s2, board             # Pointer to the current board cell
    la    $s3, effect_dirty_tiles
    move  $s4, $a0               # 1 = all tiles, 0 = dirty tiles only
    li    $s0, 0                 # Board row

draw_board_row:
    li    $s1, 0                 # Board column

draw_board_col:
    lbu   $t0, 0($s3)
    sb    $zero, 0($s3)           # The new effect frame will mark its own tiles.
    or    $t0, $t0, $s4
    beq   $t0, $zero, draw_board_next_col
    nop

    addiu $a0, $s0, 1            # Screen row, including top border
    addiu $a1, $s1, 1            # Screen column, including left border

    jal restore_mural_tile
    nop

    lw    $a2, 0($s2)            # Bubble colour ID
    beq   $a2, $zero, draw_board_next_col
    nop

    addiu $a0, $s0, 1            # Reload coordinates after draw_unit
    addiu $a1, $s1, 1
    jal   draw_bubble
    nop

draw_board_next_col:
    addiu $s2, $s2, 4            # Advance one board word
    addiu $s3, $s3, 1            # Advance one dirty flag
    addiu $s1, $s1, 1            # Advance one column
    li    $t0, PLAYFIELD_COLS
    blt   $s1, $t0, draw_board_col
    nop

    addiu $s0, $s0, 1
    li    $t0, PLAYFIELD_ROWS
    blt   $s0, $t0, draw_board_row
    nop

    lw    $s4, 0($sp)
    lw    $s3, 4($sp)
    lw    $s2, 8($sp)
    lw    $s1, 12($sp)
    lw    $s0, 16($sp)
    lw    $ra, 20($sp)
    addiu $sp, $sp, 24
    jr    $ra
    nop

draw_mural:
    la    $t0, art_mural_pixels
    la    $t1, art_mural_pixels_end
    la    $t2, art_mural_pal
    lw    $t3, ADDR_DSPL

draw_mural_loop:
    lbu   $t4, 0($t0)       # One palette index
    sll   $t4, $t4, 2       # Four bytes per palette entry
    addu  $t4, $t2, $t4
    lw    $t5, 0($t4)
    sw    $t5, 0($t3)

    addiu $t0, $t0, 1       # Next source byte
    addiu $t3, $t3, 4       # Next framebuffer word
    bne   $t0, $t1, draw_mural_loop
    nop
    jr    $ra
    nop


##############################################################################
# 09 | Wave advancement and bottom-row check
##############################################################################
# advance_bubble_rows copies from bottom to top because source and destination
# overlap. This order preserves each source cell until it has been copied.

advance_bubble_rows:

    addiu $sp, $sp, -8
    sw $ra, 4($sp)

    la $t0, board                       # $t0 = board base.
    li $t1, PLAYFIELD_ROWS              # $t1 = board row count.
    li $t2, PLAYFIELD_COLS              # $t2 = board column count.

    mul $t3, $t1, $t2                   # $t3 = total number of cells.
    addiu $t3, $t3, -1                  # $t3 = zero-based index of the last cell.
    sll $t3, $t3, 2                     # Convert the last index to a byte offset.
    addu $t4, $t0, $t3                  # $t4 = destination cursor, starting at the last cell.

    sll $t5, $t2, 2                     # $t5 = board row stride in bytes (7 words x 4).
    subu $t6, $t4, $t5                  # $t6 = source cursor, one row above destination.

    addiu $t7, $t1, -1                  # $t7 = source rows to move.
    mul $t7, $t7, $t2                   # $t7 = cells left to copy.

advance_bubble_rows_loop:
    lw $t8, 0($t6)                      # $t8 = colour ID from the source cell.
    sw $t8, 0($t4)                      # Store it one row below its original position.

    addiu $t6, $t6, -4                  # Step backward to the previous source word.
    addiu $t4, $t4, -4                  # Step backward to the previous destination word.
    addiu $t7, $t7, -1                  # One fewer cell left to copy.

    bgtz $t7, advance_bubble_rows_loop
    nop

    li $a0, 0                           # $a0 = top board row after moving existing rows.
    jal fill_bubble_row
    nop

    lw $ra, 4($sp)
    addiu $sp, $sp, 8

    jr $ra
    nop

# check_game_over inspects every column in the last board row.
# It sets game_over on the first occupied cell and leaves the existing flag otherwise.
check_game_over:

    la $t0, board                       # $t0 = board base.

    li $t1, PLAYFIELD_ROWS
    addiu $t1, $t1, -1                  # $t1 = last logical board row, row 13.

    li $t2, PLAYFIELD_COLS
    mul $t1, $t1, $t2                   # $t1 = cell index of the first cell in the last row.
    sll $t1, $t1, 2                     # Convert that index to a byte offset.

    addu $t0, $t0, $t1                  # $t0 = address of the first cell in the bottom row.

    li $t2, PLAYFIELD_COLS              # $t2 = columns left to check in that row.

check_game_over_loop:
    lw $t3, 0($t0)                      # $t3 = colour ID at the current bottom-row cell.

    bne $t3, $zero, game_over_reached   # Any occupied cell on this row sets game_over.
    nop

    addiu $t0, $t0, 4                   # Advance to the next bottom-row word.
    addiu $t2, $t2, -1

    bgtz $t2, check_game_over_loop
    nop

    jr $ra
    nop

game_over_reached:
    li $t3, 1
    sw $t3, game_over                   # Record game over in memory.

    jr $ra
    nop

##############################################################################
# 10 | Match detection, removal, and flood fill
##############################################################################
# detect_vertical_matches is the whole-board scanner. It resets the marker array
# and marks vertical triples. The current throw path uses a local trigger instead.

detect_vertical_matches:

    la $t0, match_marks                 # $t0 = cursor over the match-marker bytes.
    li $t1, 98                          # $t1 = marker bytes left to clear.

clear_match_marks_loop:
    sb $zero, 0($t0)                    # Reset this cell's match marker to unmarked.
    addiu $t0, $t0, 1                   # Advance by one byte.
    addiu $t1, $t1, -1

    bgtz $t1, clear_match_marks_loop
    nop

    la $t0, board                       # $t0 = base of the board's word array.
    la $t1, match_marks                 # $t1 = base of the byte array of match markers.

    li $t2, 0                           # $t2 = candidate starting row.

detect_match_row_loop:
    li $t3, 0                           # $t3 = candidate column, reset for each row.

detect_match_col_loop:
    li $t4, PLAYFIELD_COLS
    mul $t5, $t2, $t4                   # $t5 = index of the row's first cell.
    addu $t5, $t5, $t3                  # $t5 = candidate cell index (row x columns + column).

    sll $t6, $t5, 2                     # $t6 = board byte offset of the candidate cell.
    addu $t7, $t0, $t6                  # $t7 = address of the candidate board word.

    lw $t8, 0($t7)                      # $t8 = candidate colour ID.

    beq $t8, $zero, detect_match_next_col  # Empty cells cannot start a match.
    nop

    lw $t9, 28($t7)                     # $t9 = same-column cell one row below (+28 bytes).
    bne $t8, $t9, detect_match_next_col
    nop

    lw $t9, 56($t7)                     # $t9 = same-column cell two rows below (+56 bytes).
    bne $t8, $t9, detect_match_next_col
    nop

    addu $t7, $t1, $t5                  # $t7 = candidate marker address (one byte per cell).
    li $t9, 1

    sb $t9, 0($t7)                      # Mark the candidate cell.
    sb $t9, 7($t7)                      # Mark one row below (+7 marker bytes).
    sb $t9, 14($t7)                     # Mark two rows below (+14 marker bytes).

detect_match_next_col:
    addiu $t3, $t3, 1                   # Try the next column in the same starting row.

    li $t4, PLAYFIELD_COLS
    blt $t3, $t4, detect_match_col_loop
    nop

    addiu $t2, $t2, 1                   # Move down to the next candidate starting row.

    li $t4, PLAYFIELD_ROWS
    addiu $t4, $t4, -2                  # Exclusive limit: last legal start row is 11.

    blt $t2, $t4, detect_match_row_loop
    nop

    jr $ra
    nop

# Pop matched bubbles immediately, then check the remaining board for support.
# Returns the number of matched bubbles in $v0.
remove_marked_bubbles:
    addiu $sp, $sp, -8
    sw    $ra, 4($sp)

    move  $a0, $zero
    jal   queue_marked_bubbles
    nop

    beq   $v0, $zero, remove_marked_finished
    nop
    sw    $v0, 0($sp)                   # Keep the match count across the support check.
    jal   drop_unsupported_bubbles
    nop
    lw    $v0, 0($sp)

remove_marked_finished:
    lw    $ra, 4($sp)
    addiu $sp, $sp, 8
    jr    $ra
    nop

# Move marked cells out of the board and start all their effects on one timestamp.
# $a0 = fall time before the burst (0 for matches). $v0 = number removed.
queue_marked_bubbles:
    move  $t9, $a0                      # Preserve the fall duration across the clock syscall.
    li    $v0, 30
    syscall
    la    $t0, board
    la    $t1, match_marks
    lw    $t2, bubble_effect_count
    sll   $t3, $t2, 4                   # Sixteen bytes per effect record.
    la    $t4, bubble_effects
    addu  $t4, $t4, $t3                 # First free record.
    move  $t5, $zero                    # Linear board index.
    move  $v0, $zero

queue_marked_cell:
    lbu   $t6, 0($t1)
    beq   $t6, $zero, queue_marked_next
    nop
    lw    $t7, 0($t0)
    sb    $zero, 0($t1)                 # Release the scratch mark for the next traversal.
    beq   $t7, $zero, queue_marked_next
    nop
    sw    $zero, 0($t0)                 # Falling bubbles stop participating in board logic here.
    addiu $v0, $v0, 1
    sltiu $t6, $t2, BUBBLE_EFFECT_CAPACITY
    beq   $t6, $zero, queue_marked_next
    nop
    sw    $t7, 0($t4)                   # Colour ID.
    sw    $t5, 4($t4)                   # Starting board cell.
    sw    $a0, 8($t4)                   # Batch start time in milliseconds.
    sw    $t9, 12($t4)                  # Time spent falling before the burst.
    addiu $t4, $t4, 16
    addiu $t2, $t2, 1

queue_marked_next:
    addiu $t0, $t0, 4
    addiu $t1, $t1, 1
    addiu $t5, $t5, 1
    sltiu $t6, $t5, BOARD_CELLS
    bne   $t6, $zero, queue_marked_cell
    nop

    sw    $t2, bubble_effect_count
    lw    $t0, points_per_bubble
    mul   $t1, $v0, $t0                 # Score each bubble removed in this batch once.
    lw    $t2, player_score
    addu  $t2, $t2, $t1
    sw    $t2, player_score
    jr    $ra
    nop

# Paint effects over the cleaned board. Elapsed time controls both vertical motion
# and sprite changes, so the input loop can continue throughout the animation.
draw_bubble_effects:
    lw    $t0, bubble_effect_count
    beq   $t0, $zero, draw_bubble_effects_empty
    nop
    addiu $sp, $sp, -24
    sw    $ra, 20($sp)
    sw    $s0, 16($sp)
    sw    $s1, 12($sp)
    sw    $s2, 8($sp)
    sw    $s3, 4($sp)

    la    $s0, bubble_effects           # Current effect record.
    sll   $t0, $t0, 4
    addu  $s1, $s0, $t0                 # End of the live records.
    li    $v0, 30
    syscall
    move  $s2, $a0                      # One wall-clock sample for the whole frame.

draw_bubble_effect:
    beq   $s0, $s1, draw_bubble_effects_done
    nop
    lw    $t0, 8($s0)
    subu  $t0, $s2, $t0                 # Time since this effect started, including clock wrap.
    lw    $t1, 12($s0)
    addiu $t2, $t1, BUBBLE_POP_FRAME_MS
    addiu $t2, $t2, BUBBLE_POP_FRAME_MS
    sltu  $t3, $t0, $t2
    beq   $t3, $zero, expire_bubble_effect
    nop

    lw    $t4, 4($s0)
    li    $t5, PLAYFIELD_COLS
    divu  $t4, $t5
    mflo  $a1                           # Starting board row.
    mfhi  $s3                           # Starting board column.
    addiu $a1, $a1, 1
    sll   $a1, $a1, 4                   # Starting bitmap y.
    addiu $a0, $s3, 1
    sll   $a0, $a0, 4                   # Bitmap x is fixed for the entire effect.
    beq   $t1, $zero, choose_effect_sprite
    nop
    srl   $t3, $t0, 4                   # One pixel per 16 ms, including during the burst.
    addu  $a1, $a1, $t3

choose_effect_sprite:
    lw    $t4, 0($s0)                   # Colour ID.
    sltu  $t2, $t0, $t1
    beq   $t2, $zero, choose_burst_sprite
    nop
    sll   $t4, $t4, 2
    la    $a3, art_bubble_palette_table
    addu  $a3, $a3, $t4
    lw    $a3, 0($a3)
    la    $a2, art_bubble_pixels
    j     mark_effect_tiles
    nop

choose_burst_sprite:
    addiu $t4, $t4, -1
    sll   $t4, $t4, 4
    la    $a3, bubble_pop_palettes
    addu  $a3, $a3, $t4
    subu  $t0, $t0, $t1                 # Time since the burst began.
    sltiu $t0, $t0, BUBBLE_POP_FRAME_MS
    la    $a2, bubble_pop_flash_pixels
    bne   $t0, $zero, mark_effect_tiles
    nop
    la    $a2, bubble_pop_sparks_pixels

mark_effect_tiles:
    sltiu $t0, $a1, BOARD_BOTTOM_Y
    beq   $t0, $zero, next_bubble_effect
    nop
    srl   $t0, $a1, 4
    addiu $t0, $t0, -1                  # Board row under the top of the moving sprite.
    li    $t1, PLAYFIELD_COLS
    mul   $t0, $t0, $t1
    addu  $t0, $t0, $s3
    la    $t2, effect_dirty_tiles
    addu  $t2, $t2, $t0
    li    $t3, 1
    sb    $t3, 0($t2)
    andi  $t4, $a1, 15
    beq   $t4, $zero, paint_bubble_effect
    nop
    addu  $t0, $t0, $t1                 # Sprite crosses into the tile one row lower.
    sltiu $t0, $t0, BOARD_CELLS
    beq   $t0, $zero, paint_bubble_effect
    nop
    addu  $t2, $t2, $t1
    sb    $t3, 0($t2)

paint_bubble_effect:
    jal   draw_board_effect_sprite
    nop

next_bubble_effect:
    addiu $s0, $s0, 16
    j     draw_bubble_effect
    nop

expire_bubble_effect:
    addiu $s1, $s1, -16                 # Fill the expired slot with the last live record.
    lw    $t0, 0($s1)
    lw    $t1, 4($s1)
    lw    $t2, 8($s1)
    lw    $t3, 12($s1)
    sw    $t0, 0($s0)
    sw    $t1, 4($s0)
    sw    $t2, 8($s0)
    sw    $t3, 12($s0)
    j     draw_bubble_effect            # Process the record that moved into this slot.
    nop

draw_bubble_effects_done:
    la    $t0, bubble_effects
    subu  $t0, $s1, $t0
    srl   $t0, $t0, 4
    sw    $t0, bubble_effect_count
    lw    $s3, 4($sp)
    lw    $s2, 8($sp)
    lw    $s1, 12($sp)
    lw    $s0, 16($sp)
    lw    $ra, 20($sp)
    addiu $sp, $sp, 24

draw_bubble_effects_empty:
    jr    $ra
    nop

# Begin with clear match_marks. Flood from the frame through all colours, then
# mark the disconnected bubbles as one falling batch.
drop_unsupported_bubbles:
    addiu $sp, $sp, -24
    sw    $ra, 20($sp)
    sw    $s0, 16($sp)
    sw    $s1, 12($sp)
    sw    $s2, 8($sp)
    sw    $s3, 4($sp)

    li    $s0, 0                        # Current board row.
    li    $s2, PLAYFIELD_ROWS
    addiu $s2, $s2, -1                  # Bottom edge row.
    li    $s3, PLAYFIELD_COLS
    addiu $s3, $s3, -1                  # Right edge column.

support_scan_row:
    li    $s1, 0                        # Current board column.

support_scan_cell:
    beq   $s0, $zero, support_seed      # Top edge.
    nop
    beq   $s0, $s2, support_seed        # Bottom edge.
    nop
    beq   $s1, $zero, support_seed      # Left edge.
    nop
    bne   $s1, $s3, support_next_cell   # Skip interior cells as seeds.
    nop

support_seed:
    move  $a0, $s0
    move  $a1, $s1
    move  $a2, $zero                    # Traverse occupied neighbours of any colour.
    jal   process_neighbouring_matches
    nop

support_next_cell:
    addiu $s1, $s1, 1
    ble   $s1, $s3, support_scan_cell
    nop
    addiu $s0, $s0, 1
    ble   $s0, $s2, support_scan_row
    nop

    la    $t0, board
    la    $t1, match_marks
    li    $t2, PLAYFIELD_ROWS
    li    $t3, PLAYFIELD_COLS
    mul   $t2, $t2, $t3                 # Number of board cells to sweep.

support_sweep:
    lbu   $t3, 0($t1)
    sltiu $t3, $t3, 1                   # Previously unmarked means unsupported.
    lw    $t4, 0($t0)
    sltu  $t4, $zero, $t4               # Only occupied cells can pop.
    and   $t3, $t3, $t4
    sb    $t3, 0($t1)                   # Keep only the markers for detached bubbles.
    addiu $t0, $t0, 4
    addiu $t1, $t1, 1
    addiu $t2, $t2, -1
    bgtz  $t2, support_sweep
    nop

    li    $a0, BUBBLE_FALL_MS
    jal   queue_marked_bubbles
    nop

    lw    $s3, 4($sp)
    lw    $s2, 8($sp)
    lw    $s1, 12($sp)
    lw    $s0, 16($sp)
    lw    $ra, 20($sp)
    addiu $sp, $sp, 24
    jr    $ra
    nop

# process_neighbouring_matches marks a connected group without editing the board.
# Inputs: $a0 = board row, $a1 = board column, $a2 = colour ID for matches
# or zero to follow any occupied cell during the frame support check.
# Checks coordinates, occupancy, colour, and visit state before recursing.
process_neighbouring_matches:

    # Unsigned comparisons reject negative coordinates as well as upper-bound overflow.
    sltiu $t0, $a0, PLAYFIELD_ROWS      # $t0 = 1 only for board rows 0-13 (unsigned check).
    beq   $t0, $zero, neighbour_done
    nop
    sltiu $t0, $a1, PLAYFIELD_COLS      # $t0 = 1 only for board columns 0-6.
    beq   $t0, $zero, neighbour_done
    nop

    li   $t0, PLAYFIELD_COLS
    mul  $t1, $a0, $t0                  # $t1 = index of the first cell in this row.
    addu $t1, $t1, $a1                  # $t1 = index of the current cell.

    la   $t2, board
    sll  $t3, $t1, 2                    # $t3 = board byte offset (cell index x 4).
    addu $t2, $t2, $t3                  # $t2 = address of the current board word.
    lw   $t4, 0($t2)                    # $t4 = colour stored in this board cell.
    beq  $t4, $zero, neighbour_done    # Empty cells cannot connect two bubbles.
    nop
    beq  $a2, $zero, neighbour_check_mark
    nop
    bne  $t4, $a2, neighbour_done       # Stop this branch if the colour differs from the seed.
    nop

neighbour_check_mark:
    la   $t2, match_marks
    addu $t2, $t2, $t1                  # $t2 = address of this cell's byte-sized marker.
    lbu  $t4, 0($t2)                    # $t4 = existing visit marker.
    bne  $t4, $zero, neighbour_done     # Stop this branch if a previous call visited this cell.
    nop

    li $t4, 1
    sb $t4, 0($t2)                      # Mark before recursing so neighbours cannot revisit it.

    addiu $sp, $sp, -16                 # Each visited cell gets its own saved register frame.
    sw    $ra, 12($sp)                  # Save the return address for this recursion level.
    sw    $s0, 8($sp)
    sw    $s1, 4($sp)
    sw    $s2, 0($sp)

    move $s0, $a0                       # $s0 = this cell's row across all four calls.
    move $s1, $a1                       # $s1 = this cell's column across all four calls.
    move $s2, $a2                       # $s2 = target colour across all four calls.

    addiu $a0, $s0, -1                  # Up: same column, previous row.
    move  $a1, $s1
    move  $a2, $s2
    jal   process_neighbouring_matches
    nop

    addiu $a0, $s0, 1                   # Down: same column, next row.
    move  $a1, $s1
    move  $a2, $s2
    jal   process_neighbouring_matches
    nop

    move  $a0, $s0
    addiu $a1, $s1, -1                  # Left: same row, previous column.
    move  $a2, $s2
    jal   process_neighbouring_matches
    nop

    move  $a0, $s0
    addiu $a1, $s1, 1                   # Right: same row, next column.
    move  $a2, $s2
    jal   process_neighbouring_matches
    nop

    lw    $s2, 0($sp)
    lw    $s1, 4($sp)
    lw    $s0, 8($sp)
    lw    $ra, 12($sp)
    addiu $sp, $sp, 16                  # Release this call's frame after all neighbours return.

# Base cases reach this return without having allocated a stack frame.
neighbour_done:
    jr $ra
    nop

##############################################################################
# 11 | Palette lookup and scaled bitmap drawing
##############################################################################
# get_colour($a0 = colour ID) returns a packed RGB word in $v0.

get_colour:
    la $t0, bubble_palette              # $t0 = first palette word.
    sll $t1, $a0, 2                     # $t1 = palette offset in bytes (colour ID x 4).
    add $t0, $t0, $t1                   # $t0 = address of the selected palette word.
    lw  $v0, 0($t0)                     # $v0 = packed RGB word for the caller.

    jr $ra
    nop

# draw_unit($a0 = logical row, $a1 = logical column, $a2 = colour ID)
# fills a CELL_SCALE x CELL_SCALE square in the bitmap.
draw_unit:
    addiu $sp, $sp, -16
    sw    $ra, 12($sp)                  # Preserve the link back to the drawing caller.
    sw    $a0, 8($sp)                   # Save the logical row before reusing $a0.
    sw    $a1, 4($sp)                   # Save the logical column across get_colour.

    move $a0, $a2                       # $a0 = palette index expected by get_colour.
    jal  get_colour
    nop

    lw   $t0, 8($sp)                    # $t0 = original logical screen row.
    lw   $t1, 4($sp)                    # $t1 = original logical screen column.
    li   $t2, BITMAP_SIZE_UNITS         # $t2 = number of addressable units across the bitmap.
    li   $t4, CELL_SCALE                # $t4 = width and height of one logical cell in bitmap units.

    # Top-left offset in bytes = 4 * ((row * scale) * bitmap width + column * scale).
    mul  $t0, $t0, $t4                  # $t0 = topmost bitmap row of the cell.
    mul  $t1, $t1, $t4                  # $t1 = leftmost bitmap column of the cell.
    mul  $t0, $t0, $t2                  # $t0 = first bitmap unit index in the scaled row.
    addu $t0, $t0, $t1                  # Add the scaled column to get the first unit's index.
    sll  $t0, $t0, 2                    # Convert bitmap unit index to byte offset (x4).

    lw   $t3, ADDR_DSPL                 # $t3 = base address of the bitmap.
    addu $t3, $t3, $t0                  # $t3 = left edge address of the current bitmap row.
    sll  $t2, $t2, 2                    # $t2 = bitmap row stride in bytes.
    move $t5, $t4                       # $t5 = number of bitmap rows left to fill.

draw_unit_row_loop:
    move $t6, $t3                       # $t6 = horizontal cursor for this bitmap row.
    move $t7, $t4                       # $t7 = bitmap units left to fill in this row.

draw_unit_col_loop:
    sw    $v0, 0($t6)                   # Write the packed RGB value returned in $v0.
    addiu $t6, $t6, 4                   # Move one unit right (one word).
    addiu $t7, $t7, -1                  # One fewer unit left in this row.
    bgtz  $t7, draw_unit_col_loop
    nop

    addu  $t3, $t3, $t2                 # Advance the row start by one bitmap row stride.
    addiu $t5, $t5, -1                  # One fewer bitmap row left to fill.
    bgtz  $t5, draw_unit_row_loop
    nop

    lw    $ra, 12($sp)
    addiu $sp, $sp, 16
    jr    $ra
    nop

##############################################################################
# 12 | Player and staff charge
##############################################################################
# Draw the wizard, then tint and grow his staff orb for held bubbles.
# The visible charge caps at three. Throwing still uses the full held count.

draw_player:
    addiu $sp, $sp, -16
    sw    $ra, 12($sp)
    sw    $s0, 8($sp)
    sw    $s1, 4($sp)

    lw    $s0, player_col
    addiu $s0, $s0, 1                   # Include the left frame column.
    sll   $s0, $s0, 4                   # Bitmap x.
    li    $s1, PLAYER_ROW
    sll   $s1, $s1, 4                   # Bitmap y.

    move  $a0, $s0
    move  $a1, $s1
    la    $a2, art_player_pixels
    la    $a3, art_player_pal
    jal   draw_sprite
    nop

    lw    $t0, held_count
    blez  $t0, draw_player_finished     # The base art already has the normal staff.
    nop
    lw    $t1, held_colour
    addiu $t1, $t1, -1                  # Colour IDs 1–4 map to palette rows 0–3.
    sltiu $t2, $t1, 4
    beq   $t2, $zero, draw_player_finished
    nop

    sltiu $t2, $t0, 3
    bne   $t2, $zero, draw_player_charge
    nop
    li    $t0, 3                        # Show max charge for three or more.

draw_player_charge:
    addiu $t0, $t0, -1
    sll   $t0, $t0, 8                   # Each charge frame uses 256 bytes.
    la    $a2, art_staff_charge_frames
    addu  $a2, $a2, $t0
    sll   $t1, $t1, 4                   # Each colour palette uses 16 bytes.

    lw    $t2, staff_pulse_bright
    la    $a3, bubble_pop_palettes      # Reuse the original bright charge palette.
    bne   $t2, $zero, draw_player_charge_palette
    nop
    la    $a3, staff_dim_palettes       # Select the dim palette for this frame.

draw_player_charge_palette:
    addu  $a3, $a3, $t1
    move  $a0, $s0
    move  $a1, $s1
    jal   draw_sprite
    nop

draw_player_finished:
    lw    $s1, 4($sp)
    lw    $s0, 8($sp)
    lw    $ra, 12($sp)
    addiu $sp, $sp, 16
    jr    $ra
    nop

# Alternate the staff's brightness without changing the held stack.
# Returns 1 in $v0 when a visible staff charge needs repainting.
update_staff_pulse:
    li    $v0, 30                       # Read the current wall-clock time.
    syscall

    lw    $t0, last_staff_pulse_time_ms
    subu  $t1, $a0, $t0                 # Unsigned elapsed time handles low-word wrap.
    sltiu $t2, $t1, STAFF_PULSE_MS

    move  $v0, $zero                    # No repaint needed by default.
    bne   $t2, $zero, update_staff_pulse_done
    nop

    sw    $a0, last_staff_pulse_time_ms
    lw    $t0, staff_pulse_bright
    xori  $t0, $t0, 1                   # Alternate between bright and dim.
    sw    $t0, staff_pulse_bright

    lw    $t0, held_count
    sltu  $v0, $zero, $t0               # Only repaint when the staff is charged.

update_staff_pulse_done:
    jr    $ra
    nop

# Toggle the aiming guide when its flash interval has elapsed.
# Returns 1 in $v0 if visibility changed, otherwise 0.
update_aim_guide:
    li    $v0, 30                       # Read the current wall-clock time.
    syscall

    lw    $t0, last_aim_flash_time_ms
    subu  $t1, $a0, $t0                 # Unsigned elapsed time handles low-word wrap.
    sltiu $t2, $t1, AIM_FLASH_MS

    move  $v0, $zero                    # No visibility change by default.
    bne   $t2, $zero, update_aim_guide_done
    nop

    sw    $a0, last_aim_flash_time_ms
    lw    $t0, aim_guide_visible
    xori  $t0, $t0, 1                   # Toggle between visible and hidden.
    sw    $t0, aim_guide_visible
    li    $v0, 1                        # The previous guide needs repainting.

update_aim_guide_done:
    jr    $ra
    nop

# Mark the leading bubble's landing cell, then dot the path to the wizard.
# Empty hands preview a single bubble in grey.
# The guide alternates between visible and hidden as the timer advances.
draw_throw_guide:
    addiu $sp, $sp, -16
    sw    $ra, 12($sp)
    sw    $s0, 8($sp)
    sw    $s1, 4($sp)
    sw    $s2, 0($sp)

    lw    $t0, aim_guide_visible
    beq   $t0, $zero, draw_throw_guide_restore
    nop

    lw    $a1, held_count
    bne   $a1, $zero, draw_throw_guide_held_tint
    nop
    li    $a1, 1                        # Preview a single bubble when empty-handed.
    li    $s2, AIM_EMPTY_TINT
    j     draw_throw_guide_landing
    nop

draw_throw_guide_held_tint:
    lw    $t0, held_colour
    addiu $t0, $t0, -1
    sltiu $t1, $t0, 4
    beq   $t1, $zero, draw_throw_guide_restore
    nop
    sll   $t0, $t0, 4
    la    $t1, bubble_pop_palettes
    addu  $t1, $t1, $t0
    lw    $s2, 8($t1)                   # Use the bubble colour's bright accent.

draw_throw_guide_landing:
    lw    $a0, player_col
    jal   find_throw_landing
    nop
    bltz  $v0, draw_throw_guide_restore # The whole held stack must fit.
    nop

    lw    $s0, player_col
    addiu $s0, $s0, 1                   # Include the left frame.
    sll   $s0, $s0, 4
    addiu $s0, $s0, 7                   # Centre the path in the bubble's column.
    addiu $s1, $v0, 1                   # Include the top frame.
    sll   $s1, $s1, 4
    addiu $s1, $s1, 4                   # Place the aim mark near the top of the landing cell.

    addiu $a0, $s0, -4
    move  $a1, $s1
    li    $a2, 9                        # A wider mark shows the landing cell.
    move  $a3, $s2
    jal   blend_aim_mark
    nop

    addiu $s1, $s1, 6                   # Leave a gap before the first dot.

draw_throw_guide_dot:
    li    $t0, AIM_LAST_DOT_Y
    bgt   $s1, $t0, draw_throw_guide_restore
    nop
    addiu $a0, $s0, -1
    move  $a1, $s1
    li    $a2, 3
    move  $a3, $s2
    jal   blend_aim_mark
    nop
    addiu $s1, $s1, AIM_DOT_STEP
    j     draw_throw_guide_dot
    nop

draw_throw_guide_restore:
    lw    $s2, 0($sp)
    lw    $s1, 4($sp)
    lw    $s0, 8($sp)
    lw    $ra, 12($sp)
    addiu $sp, $sp, 16
    jr    $ra
    nop

# Blend a two-pixel-high mark with the original mural. $a0/$a1 are bitmap
# x/y, $a2 is the width, and $a3 is the tint. The guide crosses empty cells,
# so sampling the mural keeps the tint stable across repeated redraws.
blend_aim_mark:
    sll   $t0, $a1, 8
    addu  $t0, $t0, $a0                 # Mural pixel index = y * 256 + x.
    la    $t1, art_mural_pixels
    addu  $t1, $t1, $t0
    sll   $t0, $t0, 2                   # Each framebuffer pixel is a word.
    lw    $t2, ADDR_DSPL
    addu  $t2, $t2, $t0
    la    $t3, art_mural_pal
    li    $t4, 2                        # Rows left in this mark.
    li    $t9, 0x00FEFEFE               # Keep RGB channels separate when shifting.

blend_aim_row:
    move  $t0, $a2                      # Pixels left in the row.
    move  $t5, $t1                      # Mural cursor.
    move  $t6, $t2                      # Framebuffer cursor.

blend_aim_pixel:
    lbu   $t7, 0($t5)
    sll   $t7, $t7, 2
    addu  $t7, $t7, $t3
    lw    $t7, 0($t7)                   # Original packed RGB from the mural.
    and   $t8, $t7, $a3                 # Bits common to both colours.
    xor   $t7, $t7, $a3                 # Average the differing bits.
    and   $t7, $t7, $t9
    srl   $t7, $t7, 1
    addu  $t7, $t7, $t8                 # Floor of (mural + tint) / 2 in each channel.
    sw    $t7, 0($t6)
    addiu $t5, $t5, 1
    addiu $t6, $t6, 4
    addiu $t0, $t0, -1
    bgtz  $t0, blend_aim_pixel
    nop

    addiu $t1, $t1, 256
    addiu $t2, $t2, 1024
    addiu $t4, $t4, -1
    bgtz  $t4, blend_aim_row
    nop
    jr    $ra
    nop

# Draw the stack just outside the right frame on the player's row. For counts
# beyond the available tiles, a single icon and a multiplier show the exact total.
draw_held_bubbles:
    lw    $t0, held_count
    lw    $t1, held_colour
    lw    $t2, last_drawn_held_count
    xor   $t2, $t2, $t0
    lw    $t3, last_drawn_held_colour
    xor   $t3, $t3, $t1
    or    $t2, $t2, $t3
    beq   $t2, $zero, draw_held_bubbles_done
    nop
    sw    $t0, last_drawn_held_count
    sw    $t1, last_drawn_held_colour

    addiu $sp, $sp, -16
    sw    $ra, 12($sp)
    sw    $s0, 8($sp)
    sw    $s1, 4($sp)
    sw    $s2, 0($sp)
    move  $s0, $t0                      # Held count.
    move  $s1, $t1                      # Held colour.
    li    $s2, FRAME_COLS              # First tile past the right border.

clear_held_tile:
    li    $a0, PLAYER_ROW
    move  $a1, $s2
    jal   restore_mural_tile
    nop
    addiu $s2, $s2, 1
    addiu $t0, $s2, -FRAME_COLS
    sltiu $t0, $t0, HELD_DISPLAY_COLS
    bne   $t0, $zero, clear_held_tile
    nop

    beq   $s0, $zero, draw_held_bubbles_restore
    nop
    sltiu $t0, $s0, 8
    beq   $t0, $zero, draw_held_multiplier
    nop
    li    $s2, FRAME_COLS

draw_held_icon:
    li    $a0, PLAYER_ROW
    move  $a1, $s2
    move  $a2, $s1
    jal   draw_bubble
    nop
    addiu $s2, $s2, 1
    addiu $s0, $s0, -1
    bgtz  $s0, draw_held_icon
    nop
    j     draw_held_bubbles_restore
    nop

draw_held_multiplier:
    li    $a0, PLAYER_ROW
    li    $a1, FRAME_COLS
    move  $a2, $s1
    jal   draw_bubble
    nop
    li    $s2, PLAYER_ROW
    sll   $s2, $s2, 4
    addiu $s2, $s2, 3                   # Centre the text in the held-bubble row.
    li    $a0, 164                      # Leave four pixels between the icon and ×.
    move  $a1, $s2
    la    $a2, ui_times_glyph
    jal   draw_ui_glyph
    nop

    move  $a0, $s0
    li    $a1, 172                      # First digit starts one glyph after ×.
    move  $a2, $s2
    move  $a3, $zero                    # Left-align the held count.
    jal   draw_ui_number
    nop

draw_held_bubbles_restore:
    lw    $s2, 0($sp)
    lw    $s1, 4($sp)
    lw    $s0, 8($sp)
    lw    $ra, 12($sp)
    addiu $sp, $sp, 16

draw_held_bubbles_done:
    jr    $ra
    nop

# Draw an unsigned decimal number, including a single zero for a value of zero.
# $a0 = number, $a1 = bitmap x anchor, $a2 = bitmap y, $a3 = 1 to centre or 0 for left alignment.
draw_ui_number:
    addiu $sp, $sp, -32                 # First ten bytes can hold all digits of a word.
    sw    $ra, 28($sp)
    sw    $s0, 24($sp)
    sw    $s1, 20($sp)
    sw    $s2, 16($sp)
    move  $s0, $a1
    move  $s1, $a2
    move  $s2, $sp
    li    $t0, 10

save_ui_digit:
    divu  $a0, $t0
    mflo  $a0
    mfhi  $t1
    sb    $t1, 0($s2)                   # Store digits from least to most significant.
    addiu $s2, $s2, 1
    bne   $a0, $zero, save_ui_digit
    nop

    beq   $a3, $zero, draw_ui_digit
    nop
    subu  $t0, $s2, $sp                 # Number of digits.
    sll   $t0, $t0, 2
    subu  $s0, $s0, $t0
    addiu $s0, $s0, 1                   # Left edge = centre minus half of (8 * digits - 2).

draw_ui_digit:
    addiu $s2, $s2, -1
    lbu   $t0, 0($s2)
    li    $t1, 5
    mul   $t0, $t0, $t1                 # Five row bytes per glyph.
    la    $a2, ui_number_glyphs
    addu  $a2, $a2, $t0
    move  $a0, $s0
    move  $a1, $s1
    jal   draw_ui_glyph
    nop
    addiu $s0, $s0, 8
    bne   $s2, $sp, draw_ui_digit
    nop

    lw    $s2, 16($sp)
    lw    $s1, 20($sp)
    lw    $s0, 24($sp)
    lw    $ra, 28($sp)
    addiu $sp, $sp, 32
    jr    $ra
    nop

# Draw a sequence of 3-by-5 glyphs at double size.
# $a0 = bitmap x, $a1 = bitmap y, $a2 = glyph data, $a3 = glyph count.
draw_ui_text:
    addiu $sp, $sp, -24
    sw    $ra, 20($sp)
    sw    $s0, 16($sp)
    sw    $s1, 12($sp)
    sw    $s2, 8($sp)
    sw    $s3, 4($sp)

    move  $s0, $a0                      # Current bitmap x.
    move  $s1, $a1                      # Bitmap y stays fixed.
    move  $s2, $a2                      # Current glyph data.
    move  $s3, $a3                      # Number of glyphs left.

draw_ui_text_loop:
    beq   $s3, $zero, draw_ui_text_done
    nop

    move  $a0, $s0
    move  $a1, $s1
    move  $a2, $s2
    jal   draw_ui_glyph
    nop

    addiu $s0, $s0, 8                   # Six pixels wide with a two-pixel gap.
    addiu $s2, $s2, 5                   # Five bytes per glyph.
    addiu $s3, $s3, -1
    j     draw_ui_text_loop
    nop

draw_ui_text_done:
    lw    $s3, 4($sp)
    lw    $s2, 8($sp)
    lw    $s1, 12($sp)
    lw    $s0, 16($sp)
    lw    $ra, 20($sp)
    addiu $sp, $sp, 24
    jr    $ra
    nop

# $a0 = bitmap x, $a1 = bitmap y, $a2 = address of five glyph rows.
# Each set bit becomes a 2-by-2 block of warm gold pixels.
draw_ui_glyph:
    sll   $t0, $a1, 8
    addu  $t0, $t0, $a0
    sll   $t0, $t0, 2
    lw    $t1, ADDR_DSPL
    addu  $t0, $t0, $t1                 # Address of the glyph's top-left pixel.

    move  $t2, $a2                      # Cursor through the glyph rows.
    li    $t1, 5                        # Glyph rows left.
    li    $t7, 0x00FFE6AA               # Warm gold to match the frame.

draw_ui_glyph_row:
    lbu   $t3, 0($t2)
    li    $t4, 4                        # Test the highest of the three bits first.
    move  $t5, $t0

draw_ui_glyph_pixel:
    and   $t6, $t3, $t4
    beq   $t6, $zero, draw_ui_glyph_next
    nop

    sw    $t7, 0($t5)
    sw    $t7, 4($t5)
    sw    $t7, 1024($t5)
    sw    $t7, 1028($t5)

draw_ui_glyph_next:
    addiu $t5, $t5, 8
    srl   $t4, $t4, 1
    bne   $t4, $zero, draw_ui_glyph_pixel
    nop

    addiu $t2, $t2, 1
    addiu $t0, $t0, 2048
    addiu $t1, $t1, -1
    bgtz  $t1, draw_ui_glyph_row
    nop

    jr    $ra
    nop

# Repaint the score panel beside the upper right frame when the value changes.
draw_score_panel:
    lw    $t0, player_score
    lw    $t1, last_drawn_score
    beq   $t0, $t1, draw_score_panel_done
    nop
    sw    $t0, last_drawn_score
    addiu $sp, $sp, -8
    sw    $ra, 4($sp)

    li    $a0, 152
    li    $a1, 16
    li    $a2, 96
    li    $a3, 44
    jal   draw_bordered_ui_panel
    nop

    li    $a0, 181
    li    $a1, 24
    la    $a2, score_title_glyphs
    li    $a3, 5
    jal   draw_ui_text
    nop

    lw    $a0, player_score
    li    $a1, 200                      # Centre of the score panel.
    li    $a2, 41
    li    $a3, 1
    jal   draw_ui_number
    nop

    lw    $ra, 4($sp)
    addiu $sp, $sp, 8

draw_score_panel_done:
    jr    $ra
    nop

# $a0/$a1 = bitmap x/y, $a2/$a3 = width/height.
# Draw a gold outline with a dark purple interior.
draw_bordered_ui_panel:
    addiu $sp, $sp, -8
    sw    $ra, 4($sp)
    li    $t9, 0x00CC9F63
    jal   fill_ui_rectangle
    nop

    addiu $a0, $a0, 1
    addiu $a1, $a1, 1
    addiu $a2, $a2, -2
    addiu $a3, $a3, -2
    li    $t9, 0x00211A30
    lw    $ra, 4($sp)
    addiu $sp, $sp, 8
    j     fill_ui_rectangle
    nop

# Fill the rectangle in $a0–$a3 with the packed RGB colour in $t9.
fill_ui_rectangle:
    sll   $t0, $a1, 8
    addu  $t0, $t0, $a0
    sll   $t0, $t0, 2
    lw    $t1, ADDR_DSPL
    addu  $t0, $t0, $t1
    move  $t1, $a3                      # Rows remaining.

fill_ui_rectangle_row:
    move  $t2, $t0
    move  $t3, $a2                      # Pixels remaining in this row.

fill_ui_rectangle_pixel:
    sw    $t9, 0($t2)
    addiu $t2, $t2, 4
    addiu $t3, $t3, -1
    bgtz  $t3, fill_ui_rectangle_pixel
    nop

    addiu $t0, $t0, 1024
    addiu $t1, $t1, -1
    bgtz  $t1, fill_ui_rectangle_row
    nop
    jr    $ra
    nop

##############################################################################
# 13 | Grab bubbles
##############################################################################
# grab_bubbles searches from the bottom of the player's column. Once it finds
# a bubble, it collects the contiguous run if its colour matches the held stack
# or the player is empty-handed.

grab_bubbles:

    addiu $sp, $sp, -8
    sw $ra, 4($sp)

    lw $t0, player_col                  # $t0 = player's zero-based board column.

    la $t1, board                       # $t1 = board base, then the cursor up the player's column.
    li $t2, PLAYFIELD_ROWS
    addiu $t2, $t2, -1                  # $t2 = board row under inspection, starting at the bottom.

    li $t3, PLAYFIELD_COLS
    mul $t4, $t2, $t3                   # $t4 = first cell index in that row.
    addu $t4, $t4, $t0                  # Add the player's column to form the cell index.
    sll $t4, $t4, 2                     # Convert the cell index to a board byte offset.
    addu $t1, $t1, $t4                  # $t1 = address of the bottom cell in the player's column.

grab_find_bottom:
    lw $t5, 0($t1)                      # $t5 = candidate bubble colour (0 means empty).

    bne $t5, $zero, grab_start
    nop

    addiu $t1, $t1, -28                 # Move up one board row (7 words x 4 bytes).
    addiu $t2, $t2, -1                  # Track the row separately to stop at the top boundary.

    bgez $t2, grab_find_bottom
    nop

    j grab_bubbles_finished             # The entire column is empty.
    nop

grab_start:
    lw $t6, held_count                  # $t6 = number of bubbles already held.

    beq $t6, $zero, grab_colour_valid   # An empty hand can take any nonempty colour.
    nop

    lw $t8, held_colour                 # $t8 = colour of the existing held stack.
    bne $t5, $t8, grab_bubbles_finished  # A nonempty hand accepts only more of the same colour.
    nop

grab_colour_valid:
    sw $t5, held_colour                 # Set the held colour ID to the colour being collected.

grab_matching_loop:
    lw $t7, 0($t1)                      # $t7 = next cell's colour while climbing the column.
    bne $t7, $t5, grab_finish           # End the grab on a gap or a different colour.
    nop

    sw $zero, 0($t1)                    # Clear the board cell just added to the held stack.

    addiu $t6, $t6, 1                   # Increase the held count, including previously held bubbles.

    addiu $t1, $t1, -28                 # Move to the cell above in the same column.
    addiu $t2, $t2, -1

    bgez $t2, grab_matching_loop
    nop

grab_finish:
    sw $t6, held_count                  # Commit the updated held count before any drawing calls.

    jal drop_unsupported_bubbles        # A grab can also cut a group's path to the frame.
    nop

grab_bubbles_finished:
    lw $ra, 4($sp)
    addiu $sp, $sp, 8

    jr $ra
    nop

##############################################################################
# 14 | Throw bubbles and trigger connected matches
##############################################################################
# $a0 = column, $a1 = held count. On success, $v0 is the first landing row
# and $v1 is the address of that cell. $v0 = -1 if the stack cannot fit.
find_throw_landing:
    li    $v0, PLAYFIELD_ROWS
    li    $t0, PLAYFIELD_COLS
    mul   $t1, $v0, $t0
    addu  $t1, $t1, $a0
    sll   $t1, $t1, 2
    la    $v1, board
    addu  $v1, $v1, $t1                 # Start just after the board in this column.
    sll   $t0, $t0, 2                   # Bytes between rows in board memory.

find_throw_stack:
    beq   $v0, $zero, check_throw_fit   # Empty column: land in row zero.
    nop
    subu  $t1, $v1, $t0                 # Inspect the cell above the candidate.
    lw    $t2, 0($t1)
    bne   $t2, $zero, check_throw_fit   # Land just below the lowest occupied cell.
    nop
    move  $v1, $t1
    addiu $v0, $v0, -1
    j     find_throw_stack
    nop

check_throw_fit:
    li    $t1, PLAYFIELD_ROWS
    subu  $t1, $t1, $v0                 # Number of free rows below the stack.
    sltu  $t2, $t1, $a1
    beq   $t2, $zero, find_throw_done
    nop
    li    $v0, -1

find_throw_done:
    jr    $ra
    nop

# throw_bubbles places the held stack below the lowest occupied cell in the target
# column. A vertical triple at the landing point seeds the recursive flood fill.
# Returns $v0 = 1 after placement, or 0 if the held stack could not be placed.

throw_bubbles:

    addiu $sp, $sp, -24
    sw $ra, 20($sp)
    sw $s0, 16($sp)
    sw $s1, 12($sp)
    sw $s2, 8($sp)
    sw $s3, 4($sp)
    sw $s4, 0($sp)

    lw $s0, held_count                  # $s0 = number of bubbles to place.
    lw $s1, held_colour                 # $s1 = colour ID shared by all thrown bubbles.

    beq $s0, $zero, throw_failed
    nop

    beq $s1, $zero, throw_failed
    nop

    lw $s2, player_col                  # $s2 = target board column.

    move $a0, $s2
    move $a1, $s0
    jal  find_throw_landing             # Use the same landing calculation as the aim guide.
    nop
    bltz $v0, throw_failed
    nop
    move $s3, $v0                       # First placement row, also the flood-fill seed.
    move $s4, $v1                       # Address of the first bubble to place.

# $s4 advances by 28 bytes per bubble. On exit it points one row below
# the last placed bubble. $s3 still holds the first placed row.
throw_place_loop:
    sw $s1, 0($s4)                      # Place one bubble of the thrown colour.

    addiu $s4, $s4, 28                  # Advance the placement cursor by one board row.
    addiu $s0, $s0, -1                  # One fewer bubble left to place.

    bgtz $s0, throw_place_loop
    nop

    sw $zero, held_colour               # Clear the held colour after all placements succeed.
    sw $zero, held_count                # Clear the number of held bubbles.

    # The final bubble is at $s4 - 28. Check the two rows above it before flooding.
    # The probe at $s4 - 84 is the higher of the two prior cells.
    addiu $t0, $s4, -84                 # $t0 = two rows above the last placed bubble.
    la    $t1, board                    # $t1 = lower address bound of the board.
    sltu  $t2, $t0, $t1                 # $t2 = 1 if the candidate address is before board.
    bne   $t2, $zero, throw_succeeded   # Skip the match check before any out-of-bounds read.
    nop

    lw    $t2, 0($t0)                   # $t2 = colour two rows above the last placed bubble.
    bne   $t2, $s1, throw_succeeded
    nop

    lw    $t2, 28($t0)                  # $t2 = colour one row above the last placed bubble.
    bne   $t2, $s1, throw_succeeded
    nop

    move  $a0, $s3                      # $a0 = first placed row, saved throughout placement.
    move  $a1, $s2                      # $a1 = target board column.
    move  $a2, $s1                      # $a2 = thrown colour ID.
    jal   process_neighbouring_matches  # Mark the connected same-colour group.
    nop

    jal   remove_marked_bubbles         # Clear the board cells marked by the flood fill.
    nop

throw_succeeded:
    li $v0, 1                           # A placement succeeds whether or not it makes a match.
    j throw_finished
    nop

throw_failed:
    move $v0, $zero                     # $v0 = 0; held state was never modified.

throw_finished:
    lw $s4, 0($sp)
    lw $s3, 4($sp)
    lw $s2, 8($sp)
    lw $s1, 12($sp)
    lw $s0, 16($sp)
    lw $ra, 20($sp)
    addiu $sp, $sp, 24

    jr $ra
    nop

##############################################################################
# 15 | Keyboard polling and action dispatch
##############################################################################
# check_keyboard_inputs returns an ASCII key in $v0, or 0 if no key is ready.
# handle_key accepts the key in $a0 and dispatches to an internal action label.

check_keyboard_inputs:
    lw   $t0, ADDR_KBRD                 # $t0 = base of the keyboard registers.
    lw   $t1, 0($t0)                    # $t1 = receiver status word.
    andi $t1, $t1, 1                    # $t1 = ready bit (bit 0).

    beq  $t1, $zero, no_key
    nop

    lw   $v0, 4($t0)                    # $v0 = received character from the data register.
    jr   $ra
    nop

no_key:
    move $v0, $zero                     # $v0 = 0 tells the caller there was no key.
    jr   $ra
    nop

handle_key:
    addi $sp, $sp, -8
    sw   $ra, 4($sp)                    # Preserve the link back to game_loop across action calls.

    beq $a0, $zero, handle_key_finished  # A zero key code has no action.
    nop

    li $t0, KEY_A
    beq $t0, $a0, handle_A_press
    nop

    li $t0, KEY_D
    beq $t0, $a0, handle_D_press
    nop

    li $t0, KEY_S
    beq $t0, $a0, handle_S_press
    nop

    li $t0, KEY_W
    beq $t0, $a0, handle_W_press
    nop

    li $t0, KEY_Q
    beq $t0, $a0, handle_Q_press
    nop

    j handle_key_finished               # Unrecognized key: take the normal return path.
    nop

handle_A_press:
    la $t0, player_state                # $t0 = base of the player state words.
    lw $t1, PLAYER_COL_OFFSET($t0)      # $t1 = current zero-based player column.

    beq $t1, 0, handle_key_finished     # Column 0 is the left movement limit.

    addi $t1, $t1, -1                   # Proposed movement: one column left.
    sw   $t1, PLAYER_COL_OFFSET($t0)    # Commit the new column to player state.

    j handle_key_finished
    nop

handle_D_press:
    la $t0, player_state                # $t0 = base of the player state words.
    lw $t1, PLAYER_COL_OFFSET($t0)      # $t1 = current zero-based player column.

    li $t2, PLAYFIELD_COLS
    addi $t2, $t2, -1                   # $t2 = rightmost legal board column (6).

    beq $t1, $t2, handle_key_finished   # Already at the right edge: take the return path.

    addi $t1, $t1, 1                    # Proposed movement: one column right.
    sw   $t1, PLAYER_COL_OFFSET($t0)    # Commit the new column to player state.

    j handle_key_finished
    nop

handle_S_press:
    jal grab_bubbles
    nop

    j handle_key_finished
    nop

# W attaches the held stack to the board and checks for a match.
handle_W_press:
    jal throw_bubbles
    nop
    beq $v0, $zero, handle_key_finished
    nop
    jal check_game_over                 # A throw can leave a bubble in the bottom row.
    nop

    j handle_key_finished
    nop

handle_Q_press:
    j game_over_exit                    # Exit directly from the quit key path.
    nop

handle_key_finished:
    lw $ra, 4($sp)                      # Reload the caller's return address.
    addi $sp, $sp, 8                    # Release this handler's frame.
    jr $ra
    nop

##############################################################################
# 16 | Main input loop
##############################################################################
# Poll the wave timer every iteration, including when no key is pressed.

game_loop:
    li    $v0, 30                       # Wall-clock milliseconds: low word in $a0.
    syscall
    lw    $t0, last_wave_time_ms
    subu  $t1, $a0, $t0                # Unsigned elapsed time works across low-word wrap.
    lw    $t2, wave_interval_ms         # Read the current advancement interval.
    sltu  $t2, $t1, $t2
    beq   $t2, $zero, advance_timed_wave
    nop

    jal check_keyboard_inputs           # Poll keyboard status and return the character in $v0.
    nop

    li    $t0, KEY_P
    beq   $v0, $t0, pause_game          # Enter the pause loop before normal action dispatch.
    nop

    beq $v0, $zero, game_loop_idle      # Let active animations tick even when there is no input.
    nop

    move $a0, $v0                       # $a0 = character passed to handle_key.
    jal handle_key
    nop

    lw $t0, game_over
    bne $t0, $zero, show_game_over
    nop

    j game_loop_draw                    # Draw the board and player after processing input.
    nop

##############################################################################
# 17 | Exit and wave control
##############################################################################
# game_over_exit handles an explicit quit from any screen.
# advance_timed_wave is entered from the main loop with the current time in $a0.
# Each completed wave reduces the interval until the minimum interval is reached.

game_over_exit:
    li $v0, 10                          # Simulator exit syscall.
    syscall

advance_timed_wave:
    sw $a0, last_wave_time_ms           # Start the next interval from this wave.

    jal check_game_over                 # Check for game over before shifting any bubbles down.
    nop

    lw $t0, game_over                   # $t0 = game-over flag after the first check.
    bne $t0, $zero, show_game_over
    nop

    jal advance_bubble_rows             # Shift existing rows and generate a new top row.
    nop

    jal check_game_over                 # Check whether the wave reached the bottom row.
    nop

    lw $t0, game_over                   # $t0 = game-over flag after the wave.
    bne $t0, $zero, show_game_over
    nop

    lw    $t0, wave_interval_ms
    addiu $t0, $t0, -WAVE_SPEED_STEP_MS # Speed up the next wave.
    li    $t1, WAVE_MIN_INTERVAL_MS
    sltu  $t2, $t0, $t1
    beq   $t2, $zero, save_wave_interval
    nop

    move  $t0, $t1                      # Clamp the interval at its minimum.

save_wave_interval:
    sw    $t0, wave_interval_ms

    j game_loop_draw                    # Paint the completed wave, then resume polling input.
    nop

##############################################################################
# 18 | Repaint and frame pacing
##############################################################################
# The board draws first, then the aim guide, moving bubbles, and wizard. During
# idle animation ticks only tiles touched by the previous effect frame need repainting.
# A change in aim visibility repaints the board to remove the previous guide.
# Staff-only animation ticks repaint the wizard without repainting the board.

game_loop_draw:
    jal   update_aim_guide
    nop

game_loop_draw_board:
    jal   update_staff_pulse
    nop

    jal   draw_board
    nop

    jal   draw_held_bubbles
    nop

    jal   draw_score_panel
    nop

    j     game_loop_draw_overlays
    nop

game_loop_idle:
    jal   update_aim_guide
    nop

    bne   $v0, $zero, game_loop_draw_board # Repaint when the aiming guide flashes.
    nop

    jal   update_staff_pulse
    nop

    lw    $t0, bubble_effect_count
    bne   $t0, $zero, game_loop_draw_effects
    nop

    beq   $v0, $zero, game_loop_continue
    nop

    jal   draw_player                   # Only the staff brightness changed.
    nop

    j     game_loop_continue
    nop

game_loop_draw_effects:
    jal   draw_dirty_board
    nop

game_loop_draw_overlays:
    jal   draw_throw_guide
    nop
    jal   draw_bubble_effects
    nop
    jal   draw_player
    nop

game_loop_continue:
    li $v0, 32                          # Simulator sleep syscall.
    li $a0, 16                          # $a0 = delay in milliseconds.
    syscall

    j game_loop                         # Poll the next input after sleeping.
    nop

##############################################################################
# 19 | Pause and resume
##############################################################################
# The paused loop accepts only resume and quit input. Board and player state
# stay unchanged. On resume, shift every active timer by the pause duration
# so elapsed gameplay time excludes the time spent paused.

pause_game:
    li    $v0, 30
    syscall
    sw    $a0, pause_start_time_ms      # Record the beginning of the pause.

    jal   draw_pause_banner
    nop

pause_game_loop:
    li    $v0, 32                       # Avoid busy polling while paused.
    li    $a0, 16
    syscall

    jal   check_keyboard_inputs
    nop

    li    $t0, KEY_P
    beq   $v0, $t0, resume_game
    nop

    li    $t0, KEY_Q
    beq   $v0, $t0, game_over_exit
    nop

    j     pause_game_loop               # Ignore all other gameplay controls.
    nop

resume_game:
    jal   clear_pause_banner            # Restore the mural behind the message.
    nop

    li    $v0, 30
    syscall

    lw    $t0, pause_start_time_ms
    subu  $t1, $a0, $t0                 # Total time spent paused.

    lw    $t0, last_wave_time_ms
    addu  $t0, $t0, $t1
    sw    $t0, last_wave_time_ms        # Preserve the time remaining until the next wave.

    lw    $t0, last_aim_flash_time_ms
    addu  $t0, $t0, $t1
    sw    $t0, last_aim_flash_time_ms

    lw    $t0, last_staff_pulse_time_ms
    addu  $t0, $t0, $t1
    sw    $t0, last_staff_pulse_time_ms

    la    $t2, bubble_effects
    lw    $t3, bubble_effect_count      # Number of active burst or fall animations.

resume_effect_loop:
    beq   $t3, $zero, resume_game_done
    nop

    lw    $t4, 8($t2)                   # Effect start time within the current record.
    addu  $t4, $t4, $t1
    sw    $t4, 8($t2)

    addiu $t2, $t2, 16                  # Advance to the next effect record.
    addiu $t3, $t3, -1
    j     resume_effect_loop
    nop

resume_game_done:
    j     game_loop_draw                # Repaint the preserved game state and resume.
    nop

# Paint an 80-by-32 panel over the mural, outside the playing field.
# Its bounds are bitmap x = 160-239 and y = 112-143.
draw_pause_banner:
    lw    $t0, ADDR_DSPL
    li    $t1, 112
    sll   $t1, $t1, 8
    addiu $t1, $t1, 160
    sll   $t1, $t1, 2
    addu  $t0, $t0, $t1                 # First pixel of the pause panel.

    li    $t1, 32                       # Panel rows left.
    li    $t4, 0x00211A30               # Dark purple to match the mural.

draw_pause_banner_row:
    move  $t2, $t0
    li    $t3, 80                       # Pixels left in this row.

draw_pause_banner_pixel:
    sw    $t4, 0($t2)
    addiu $t2, $t2, 4
    addiu $t3, $t3, -1
    bgtz  $t3, draw_pause_banner_pixel
    nop

    addiu $t0, $t0, 1024                # Advance one bitmap row.
    addiu $t1, $t1, -1
    bgtz  $t1, draw_pause_banner_row
    nop

    li    $a0, 177                      # Centre the six-letter message in the panel.
    li    $a1, 123
    la    $a2, pause_message_glyphs
    li    $a3, 6
    j     draw_ui_text                  # Return directly to the pause caller.
    nop

# Restore only the ten mural tiles covered by the pause panel.
# Logical screen rows 7-8 and columns 10-14.
clear_pause_banner:
    addiu $sp, $sp, -16
    sw    $ra, 12($sp)
    sw    $s0, 8($sp)
    sw    $s1, 4($sp)

    li    $s0, 7                        # First covered screen row.

clear_pause_banner_row:
    li    $s1, 10                       # First covered screen column.

clear_pause_banner_tile:
    move  $a0, $s0
    move  $a1, $s1
    jal   restore_mural_tile
    nop

    addiu $s1, $s1, 1
    sltiu $t0, $s1, 15
    bne   $t0, $zero, clear_pause_banner_tile
    nop

    addiu $s0, $s0, 1
    sltiu $t0, $s0, 9
    bne   $t0, $zero, clear_pause_banner_row
    nop

    lw    $s1, 4($sp)
    lw    $s0, 8($sp)
    lw    $ra, 12($sp)
    addiu $sp, $sp, 16
    jr    $ra
    nop

##############################################################################
# 20 | Difficulty selection
##############################################################################
# Display the difficulty menu before gameplay starts. The selected mode sets
# the initial wave interval. All modes retain progressive wave acceleration.

select_difficulty:
    addiu $sp, $sp, -8
    sw    $ra, 4($sp)

    jal   draw_difficulty_menu
    nop

difficulty_input_loop:
    li    $v0, 32                       # Avoid busy polling while waiting.
    li    $a0, 16
    syscall

    jal   check_keyboard_inputs
    nop

    li    $t0, KEY_1
    beq   $v0, $t0, select_easy
    nop

    li    $t0, KEY_2
    beq   $v0, $t0, select_medium
    nop

    li    $t0, KEY_3
    beq   $v0, $t0, select_hard
    nop

    li    $t0, KEY_Q
    beq   $v0, $t0, game_over_exit
    nop

    j     difficulty_input_loop        # Ignore keys other than 1, 2, 3 and Q.
    nop

select_easy:
    li    $t0, WAVE_EASY_INTERVAL_MS
    li    $t1, 10
    j     save_difficulty
    nop

select_medium:
    li    $t0, WAVE_INTERVAL_MS
    li    $t1, 20
    j     save_difficulty
    nop

select_hard:
    li    $t0, WAVE_HARD_INTERVAL_MS
    li    $t1, 30

save_difficulty:
    sw    $t0, starting_wave_interval_ms
    sw    $t1, points_per_bubble

    lw    $ra, 4($sp)
    addiu $sp, $sp, 8
    jr    $ra
    nop

# Paint a centred 128-by-128 panel over the mural.
# Its bounds are bitmap x = 64-191 and y = 64-191.
draw_difficulty_menu:
    addiu $sp, $sp, -8
    sw    $ra, 4($sp)

    lw    $t0, ADDR_DSPL
    li    $t1, 64
    sll   $t1, $t1, 8
    addiu $t1, $t1, 64
    sll   $t1, $t1, 2
    addu  $t0, $t0, $t1                 # First pixel of the menu panel.

    li    $t1, 128                      # Panel rows left.
    li    $t4, 0x00211A30               # Dark purple, matching the pause panel.

draw_difficulty_menu_row:
    move  $t2, $t0
    li    $t3, 128                      # Pixels left in this row.

draw_difficulty_menu_pixel:
    sw    $t4, 0($t2)
    addiu $t2, $t2, 4
    addiu $t3, $t3, -1
    bgtz  $t3, draw_difficulty_menu_pixel
    nop

    addiu $t0, $t0, 1024                # Advance one bitmap row.
    addiu $t1, $t1, -1
    bgtz  $t1, draw_difficulty_menu_row
    nop

    # Draw the centred difficulty heading.
    li    $a0, 89
    li    $a1, 80
    la    $a2, difficulty_title_glyphs
    li    $a3, 10
    jal   draw_ui_text
    nop

    # Draw the Easy option.
    li    $a0, 96
    li    $a1, 112
    la    $a2, difficulty_easy_glyphs
    li    $a3, 6
    jal   draw_ui_text
    nop

    # Draw the Medium option.
    li    $a0, 96
    li    $a1, 136
    la    $a2, difficulty_medium_glyphs
    li    $a3, 8
    jal   draw_ui_text
    nop

    # Draw the Hard option.
    li    $a0, 96
    li    $a1, 160
    la    $a2, difficulty_hard_glyphs
    li    $a3, 6
    jal   draw_ui_text
    nop

    lw    $ra, 4($sp)
    addiu $sp, $sp, 8
    jr    $ra
    nop

##############################################################################
# 21 | Game over and retry
##############################################################################
# Leave the final board behind the results panel and poll only for retry or quit.
show_game_over:
    jal   draw_board
    nop
    jal   draw_player
    nop
    jal   draw_held_bubbles
    nop
    jal   draw_score_panel
    nop
    jal   draw_game_over_panel
    nop

game_over_input_loop:
    li    $v0, 32
    li    $a0, 16
    syscall

    jal   check_keyboard_inputs
    nop

    li    $t0, KEY_R
    beq   $v0, $t0, start_round
    nop
    li    $t0, KEY_Q
    beq   $v0, $t0, game_over_exit
    nop
    j     game_over_input_loop
    nop

draw_game_over_panel:
    addiu $sp, $sp, -8
    sw    $ra, 4($sp)

    li    $a0, 40
    li    $a1, 77
    li    $a2, 176
    li    $a3, 102
    jal   draw_bordered_ui_panel
    nop

    li    $a0, 93
    li    $a1, 91
    la    $a2, game_over_title_glyphs
    li    $a3, 9
    jal   draw_ui_text
    nop

    li    $a0, 109
    li    $a1, 113
    la    $a2, score_title_glyphs
    li    $a3, 5
    jal   draw_ui_text
    nop

    lw    $a0, player_score
    li    $a1, 128
    li    $a2, 128
    li    $a3, 1
    jal   draw_ui_number
    nop

    li    $a0, 66
    li    $a1, 155
    la    $a2, retry_hint_glyphs
    li    $a3, 7
    jal   draw_ui_text
    nop

    li    $a0, 144
    li    $a1, 155
    la    $a2, quit_hint_glyphs
    li    $a3, 6
    jal   draw_ui_text
    nop

    lw    $ra, 4($sp)
    addiu $sp, $sp, 8
    jr    $ra
    nop
