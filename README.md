# HDMI Text Terminal Controller

## 1. Overview

This project implements a real-time text terminal display controller that outputs to an HDMI display at 480p resolution (640×480) at 60Hz. The system receives ASCII text data via UART, manages a text buffer, renders glyphs from a font ROM, and streams the resulting video to an HDMI output.

### Key Features

- **UART Interface**: 115200 baud serial input for text data
- **Text Buffer**: 80×30 character display with cursor management
- **Font Rendering**: 8×16 pixel glyphs from font ROM
- **HDMI Output**: DVI-compliant 480p60 video output with differential TMDS signaling
- **Multiple Clock Domains**: Proper CDC (Clock Domain Crossing) with synchronization
- **Loopback Mode**: UART loopback testing capability
- **Clock Monitoring**: LED indicators for each clock domain health

### Target Platform

- **FPGA**: Xilinx Arty A7-35T or similar Artix-7 board
- **Language**: SystemVerilog (2017 standard)
- **Tool**: Xilinx Vivado 2022.x or later

---

## 2. Project Directory Structure

```
hdmi_controller/
├── README.md                          # This file
│
├── rtl/                               # SystemVerilog RTL source files
│   ├── hdmi_480p.sv                   # Top-level module (pixel clock generation, display pipeline)
│   ├── uart.sv                        # UART wrapper (integrates RX and TX)
│   ├── uart_rx.sv                     # UART receiver with FSM (1 start, 8 data, 1 stop)
│   ├── uart_tx.sv                     # UART transmitter with FSM
│   ├── text_terminal.sv               # Text buffer manager with cursor control
│   ├── display_timings_480p.sv        # 640×480@60Hz timing generation
│   ├── tmds_encoder_dvi.sv            # TMDS 8b/10b encoding (DVI-compliant)
│   ├── serializer.sv                  # 10-bit to 1-bit serialization for HDMI output
│   ├── fifo.sv                        # Asynchronous dual-clock FIFO with gray-code CDC
│   ├── synchronizer.sv                # 2-stage metastability synchronizer
│   ├── debouncer.sv                   # Button/signal debouncer
│   ├── edge_detector.sv               # Rising/falling/both edge detector
│   └── reset_synchronizer.sv          # Reset synchronization across clock domains
│
├── ip/                                # Xilinx IP cores
│   ├── clk_wiz_0/                     # Clock wizard: generates logic/parallel/serial clocks
│   ├── font_glyph_rom/                # Font ROM (8×16 CP437 font bitmaps)
│   ├── text_buf_bram/                 # Text buffer RAM (80×30 characters)
│   └── fifo_memory_bram/              # Additional memory IP
│
├── constraints/                       # Vivado constraints files
│   └── hdmi_arty_a7.xdc               # Pin assignments and timing constraints
│
├── scripts/                           # TCL automation scripts
│   ├── create_project.tcl             # Creates Vivado project from scratch
│   └── rtl_files.tcl                  # Lists RTL files for project inclusion
│
└── vivado/                            # Vivado project directory (generated)
    └── hdmi_controller/               # Main project folder
        ├── hdmi_controller.xpr        # Project file
        ├── hdmi_controller.gen/       # Generated files
        ├── hdmi_controller.ip_user_files/  # IP customization data
        ├── hdmi_controller.runs/      # Synthesis/implementation results
        └── hdmi_controller.srcs/      # Project sources
```

---

## 3. Project Creation Steps

### Prerequisites

- Xilinx Vivado 2022.x or later installed
- Arty A7-35T board files installed in Vivado
- SystemVerilog support enabled in Vivado

### Quick Start

#### Option A: Using TCL Scripts (Recommended)

```bash
cd hdmi_controller/vivado

# Launch Vivado in batch mode to create project
vivado -mode batch -source ../scripts/create_project.tcl

# Or launch Vivado GUI after project creation
vivado hdmi_controller/hdmi_controller.xpr
```

#### Option B: Manual Project Creation

1. **Open Vivado** and create a new project
   
   - Project name: `hdmi_controller`
   - Project location: `vivado/`
   - Device: Xilinx Arty A7-35T (xc7a35ticsg324-1L)

2. **Add RTL Source Files** (`rtl/` directory)
   
   - Add all `.sv` files except `fifo.sv` initially

3. **Add IP Cores**
   
   - Create/customize the following Xilinx IP cores:
     - **clk_wiz_0**: Clock Wizard
       - Input: 100 MHz (on-board oscillator)
       - Output 1: 25 MHz (pixel clock for 480p)
       - Output 2: 125 MHz (serial clock for DDR serializer, effective 250 Mbps)
     - **blk_mem_gen_0**: Font ROM from `ip/font_glyph_rom/font8x16_cp437.coe`
     - **blk_mem_gen_1**: Text buffer RAM from `ip/text_buf_bram/text_buf.coe`

4. **Add Constraints File**
   
   - Add `constraints/hdmi_arty_a7.xdc`

5. **Set Project Options**
   
   - Target language: SystemVerilog
   - Simulator: Vivado Simulator (or preferred)
   - Synthesis tool: Vivado Synthesis

6. **Generate HDL Wrapper** (if using IP cores)
   
   - Right-click top module → Create HDL Wrapper

7. **Synthesize & Implement**
   
   ```
   Vivado GUI: Flow → Run Synthesis → Run Implementation
   ```

8. **Generate Bitstream**
   
   ```
   Vivado GUI: Flow → Generate Bitstream
   ```

9. **Program FPGA**
   
   - Connect Arty A7 board
   - Open Hardware Manager → Connect
   - Select device → Program Device
   - Select generated `.bit` file

---

## 4. Architecture and Module Overview

### 4.1 System-Level Data Flow

```
┌─────────────────────────────────────────────────────────┐
│                  HDMI 480p Controller                    │
├─────────────────────────────────────────────────────────┤
│                                                           │
│  UART Input (115200 baud)  →  Text Buffer Management    │
│         (8-bit ASCII)           (Cursor, Scrolling)      │
│                                      ↓                    │
│                           Text Rendering Pipeline        │
│                         (Glyph fetch & expansion)        │
│                                      ↓                    │
│  Display Timing Generator  →  TMDS Encoder  →  Serializer
│  (480p@60Hz)                  (8b/10b)         (Diff pairs)
│         ↓                         ↓                ↓      │
│    Sync Signals           Encoded Symbols      HDMI Out  │
│    (Hsync, Vsync)         (Red, Green, Blue)  (RGB + clk)│
│                                                           │
└─────────────────────────────────────────────────────────┘
```

### 4.2 HDMI Pipeline Architecture

#### Module: `display_timings_480p`

Generates horizontal and vertical synchronization signals and active region flags for 480p@60Hz.

```
Input: i_pix_clk (25 MHz)
       i_reset

Logic:
  - Horizontal counter: 0-799 pixels (800 total)
    • 0-639: Active region (640 pixels)
    • 640-655: Front porch (16 pixels)
    • 656-751: Sync pulse (96 pixels)
    • 752-799: Back porch (48 pixels)

  - Vertical counter: 0-524 lines (525 total)
    • 0-479: Active region (480 lines)
    • 480-489: Front porch (10 lines)
    • 490-491: Sync pulse (2 lines)
    • 492-524: Back porch (33 lines)

Output: o_hsync (1 when sync active)
        o_vsync (1 when sync active)
        o_de (1 during active region)
        o_cord_x, o_cord_y (current pixel position)
```

#### Module: `tmds_encoder_dvi`

Encodes 8-bit RGB data into 10-bit TMDS symbols using transition-minimizing encoding for DVI compliance.

```
Input: i_pix_clk (25 MHz)
       i_data_in (8-bit color channel)
       i_ctrl_in (2-bit control signals)
       i_de (data enable flag)

Process:
  1. Transition Minimizing Encoding (TME)
     - Count ones in 8-bit data
     - Select XOR or XNOR based on count (minimize transitions)
     - Output: 9-bit q_m signal

  2. DC Balancing
     - Track accumulated disparity of 1s vs 0s
     - Invert output if disparity exceeds threshold
     - Prefix with additional bit

Output: o_tmds (10-bit encoded symbol)
        o_tmds_clk (synchronization timing)
```

#### Module: `serializer`

Converts 10-bit parallel TMDS symbols into serial bit streams and outputs differential pairs for HDMI.

```
Input: i_pixel_clk (25 MHz - parallel load clock)
       i_serial_clk (125 MHz - DDR mode, 250 Mbps per lane)
       i_symbol_red, _green, _blue (10-bit each)

Process:
  1. 10:1 Serializer (Xilinx OSERDESE2 primitive)
     - Parallel load (10 bits) at 25 MHz
     - Serial shift-out at 125 MHz (DDR mode → 250 Mbps per lane; 750 Mbps aggregate across R/G/B)

  2. Differential Output Buffer (OBUFDS)
     - Convert single-ended to differential pair
     - Impedance matched for 50Ω HDMI transmission
     - TMDS_33 I/O standard

Output: o_tmds_red_p/n (differential pair)
        o_tmds_green_p/n (differential pair)
        o_tmds_blue_p/n (differential pair)
        o_tmds_clk_p/n (differential clock)
```

#### Complete HDMI Pipeline Block Diagram

```
Display Timings        TMDS Encoder           Serializer
(480p@60Hz)            (8b/10b)               (Parallel→Serial)

Pixel Clock (25 MHz)  ──┐
                        │    8-bit RGB          10-bit symbols
                        ├─→ Transition Min ───→ 10:1 Serializer
Hsync/Vsync      ──────┤    Encoding           (125 MHz DDR)
Data Enable      ──────┤    
                        └─→ Control Sig ───→ OBUFDS (Diff Pair)

                                       ┌──→ TMDS Red P/N
                                       ├──→ TMDS Green P/N
                                       ├──→ TMDS Blue P/N
                                       └──→ TMDS Clock P/N
```

---

### 4.3 Text Rendering Pipeline Architecture

The text rendering pipeline converts character coordinates to font pixel data with 4-cycle latency.

```
Cycle N:    Compute text buffer address from (x, y) coordinates
            rd_addr = (row * 80) + col
                        ↓
Cycle N+1:  Font ROM address from ASCII character
            rom_addr = (char_code * 16) + glyph_row
            rom_output = 8-bit glyph row bitmap
                        ↓
Cycle N+2:  Select pixel from 8-bit row bitmap
            pixel = glyph_row[bit_position]
                        ↓
Cycle N+3:  Apply to video output
            Output pixel color (white for 1, black for 0)
```

#### Module: `text_terminal`

Manages the text buffer: receives ASCII characters via UART, maintains cursor position, handles carriage return and backspace.

```
Input: i_clk (logic domain clock)
       i_reset
       i_cursor_din (8-bit ASCII character)
       i_cursor_din_valid (handshake strobe)

Process:
  - Cursor position tracking (col: 0-79, row: 0-29)
  - Text buffer address calculation: addr = (row * 80) + col
  - Character storage in dual-port RAM

  - ASCII Control Handling:
    • CR (0x0D): Move to start of line
    • LF (0x0A): Move to next line (wrap to top if at bottom)
    • BS (0x08): Delete previous character, move cursor back
    • Other: Store printable ASCII (space-0x7E)

Output: o_cursor_col, o_cursor_row (current position)
        o_text_wr_addr (RAM write address)
        o_text_out, o_text_valid (write strobe)
```

#### Text Rendering Data Flow

```
UART (115200 baud)
     ↓
[ASCII char: 'A' = 0x41]
     ↓
Text Terminal (cursor management)
     ↓
[Text Buffer Write: addr=0, data=0x41]
     ↓
Display Pipeline (on pixel readout)
     ↓
[Compute: col=0, row=0 from pixel (x=0,y=0)]
     ↓
[Text Buffer Read: data=0x41 ('A')]
     ↓
[Font ROM: 0x41*16 + 0 = address 0x410]
     ↓
[Font ROM Read: 8-pixel row = 0b01111110]
     ↓
[Serialize: bit[x%8] expands to pixel]
     ↓
[Output: white pixel or black pixel]
```

---

### 4.4 UART Design: TX/RX Architecture

#### UART Receiver FSM: `uart_rx`

State machine for asynchronous serial reception (1 start, 8 data, 1 stop, 115200 baud).

```
┌─────────────────────────────────────────────────┐
│              UART RX State Machine              │
├─────────────────────────────────────────────────┤

RX_IDLE
  ├─ Wait for falling edge (start bit detection)
  └─→ RX_START_VERIFY
           │
           ├─ Wait for half bit time (BAUD_HALF)
           ├─ Verify rx line still low at 0.5× bit time
           ├─ If valid: reset counters → RX_DATA
           └─ If false alarm: RX_IDLE
                    │
RX_DATA (8 iterations)
  ├─ Wait for full bit time (BAUD_DIV)
  ├─ Sample bit at middle of bit period (cycle-to-cycle)
  ├─ Shift bit into shift register
  ├─ Increment bit counter
  └─ After 8 bits → RX_STOP
          │
RX_STOP
  ├─ Wait for full bit time
  ├─ Verify stop bit (rx line high)
  ├─ If valid: latch data, set valid flag → RX_IDLE
  └─ If error: set error flag → RX_IDLE
```

Input Synchronization & Edge Detection:

```
Asynchronous i_rx
     ↓
[2-stage synchronizer: prevents metastability]
     ↓
rx_synced (synchronized to clk domain)
     ↓
[Edge detector: finds falling edge]
     ↓
rx_falling_edge (strobed for 1 cycle)
     ↓
FSM State Transition Trigger
```

#### UART Transmitter FSM: `uart_tx`

State machine for serial transmission with configurable baud rate.

```
┌─────────────────────────────────────────────────┐
│             UART TX State Machine               │
├─────────────────────────────────────────────────┤

TX_IDLE
  ├─ tx_out = HIGH (idle state)
  ├─ tx_busy = LOW (ready for new data)
  └─ Wait for i_tx_data_in_valid strobeI
       │
TX_START
  ├─ tx_out = LOW (start bit)
  ├─ Load shift register with data
  ├─ Wait for baud tick
  └─→ TX_DATA
           │
TX_DATA (8 iterations)
  ├─ tx_out = shift_register[0] (LSB first)
  ├─ Shift right on each baud tick
  ├─ Wait for baud tick
  └─ After 8 bits → TX_STOP
          │
TX_STOP
  ├─ tx_out = HIGH (stop bit)
  ├─ Wait for baud tick
  └─→ TX_IDLE
```

Baud Rate Generator:

```
System Clock (100 MHz)
     ↓
[Divider: 100M / 115200 = ~868 cycles]
     ↓
baud_tick (strobed once per bit period)
     ↓
State transitions and bit sampling
```

#### UART Module Integration: `uart`

Wrapper combining RX and TX with loopback capability:

```
Input:  i_clk, i_reset
        i_lpbk_en (loopback enable)
        i_rx (serial input)
        i_tx_data_in, i_tx_data_valid

Process:
  if (i_lpbk_en)
    TX input = RX output (loopback mode for testing)
  else
    TX input = normal data input

Output: o_tx (serial output)
        o_rx_data_out, o_rx_data_valid
        o_rx_frame_error
```

---

### 4.5 FIFO: Asynchronous Dual-Clock Design

Asynchronous FIFO with gray-code CDC for safe cross-clock-domain operation.

```
┌──────────────────────────────────────────────────┐
│      Dual-Clock FIFO (Gray Code CDC)            │
├──────────────────────────────────────────────────┤

Write Domain (i_wr_clk)          Read Domain (i_rd_clk)
     │                                  │
[Write Pointer]                  [Read Pointer]
(binary counter)                 (binary counter)
     │                                  │
[Gray Encode]                    [Gray Encode]
     │                                  │
[2-Stage Sync] ────CDC────→ [Compare with rd_ptr]
     │                           Compute empty_next
[Compare]                               │
Compute full_next                  [2-Stage Sync] ────CDC────→
     │                                  │
     └──→ [Memory Array]              └──→
            (Single-port RAM)
```

#### Gray Code Synchronization (CDC):

- Binary to Gray: `gray = binary ^ (binary >> 1)`
- Prevents multibit hazards during pointer crossing
- Synchronized across domains using 2-stage FF chain

#### Memory Architecture:

```
Dual-port Block RAM
  Write Port:  Synchronous write @ i_wr_clk
  Read Port:   Combinational read @ i_rd_clk

Addressing:  8-entry FIFO (default)
  ADDR_WIDTH = log2(8) = 3 bits
  Pointers:   4 bits (includes MSB for full/empty)

Full Condition:   wr_ptr_gray == rd_ptr_gray_sync (with MSB inverted)
Empty Condition:  rd_ptr_gray == wr_ptr_gray_sync
```

#### Port Usage:

```
Writing (wr_clk domain):
  if (!o_full)
    Apply i_wr_din, assert i_wr_en
    Data stored at o_wr_ptr address
    o_wr_ptr incremented

Reading (rd_clk domain):
  o_rd_dout = memory[rd_ptr] (combinational)
  if (i_rd_en && !o_empty)
    o_rd_valid strobed high
    o_rd_ptr incremented
```

---

## 5. Clock Domain Architecture

The design uses three independent clock domains:

```
┌────────────────────────────────────────────┐
│          Clock Domain Crossing             │
├────────────────────────────────────────────┤

Input Clock (100 MHz)
       │
    [PLL - clk_wiz_0]
       │
   ┌───┴───┬──────────────────┐
   │       │                  │
   v       v                  v
Logic   Pixel/Parallel      Serial
Clk     Clk                 Clk
(100M)  (25M)             (125M DDR)

Domain interactions via CDC:
  - reset_synchronizer: Async → Logic clk domain
  - synchronizer: i_lpbk_en (input) → Logic clk
  - display timing: Pixel clk domain
  - text rendering: Logic clk (rd) to Pixel clk (wr)
```

---

## 6. Build & Deployment

### Synthesis & Implementation

```bash
# From Vivado GUI or TCL
vivado -mode batch -source scripts/create_project.tcl
cd vivado/hdmi_controller
vivado -mode batch -source run_synthesis.tcl  # Custom script
vivado -mode batch -source run_implementation.tcl
```

### Programming FPGA

1. Connect Arty A7-35T via USB
2. Open Hardware Manager in Vivado
3. Auto-connect to device
4. Select generated `.bit` file
5. Program device

### Testing

- **UART Loopback**: Assert `i_lpbk_en` to verify UART path
- **Display**: Connect HDMI monitor, observe text output
- **LED Indicators**: Should blink at different rates (clock health check)

---

## 7. Timing & Performance

### Critical Path

- **Logic clock**: 100Mhz (10ns period) — Clock to UART
- **Pixel/Parallel clock**: 25 MHz (40 ns period) — 480p@60Hz pixel rate
- **Serial clock**: 125 MHz (8 ns period) — DDR mode for 250 Mbps per TMDS lane (750 Mbps aggregate across R/G/B)

### Frame Timing (480p@60Hz)

- **Frame period**: 16.67 ms
- **Horizontal period**: 31.75 μs (800 pixels @ 25 MHz)
- **Vertical period**: 16.67 ms (525 lines)
- **Active pixels**: 640 × 480 = 307,200 pixels/frame

### Throughput

- **Pixel rate**: 25 Mpixels/second
- **UART rate**: 115,200 bps (effective: 11.5 KB/sec)
- **Text capacity**: 2,400 characters (80×30 grid)

---

## 8. References & Resources

- **HDMI Specification**: Version 1.3a (DVI-compatible mode)
- **TMDS Encoding**: Transition-Minimizing Disparity-Controlled Signaling
- **Xilinx Documentation**:
  - UG101: Vivado Design Suite User Guide
  - UG671: Artix-7 FPGAs Clocking Resources
  - UG627: SelectIO Resources User Guide
- **IEEE 802.3**: Transition-Minimizing Encoding Standard

---

## 9. Version History & Project Status

| Version | Date     | Status        | Notes                                             |
| ------- | -------- | ------------- | ------------------------------------------------- |
| 1.0     | Jun 2026 | **✅COMPLETE** | All functionality verified, code cleanup complete |
| 0.9     | May 2026 | Testing       | HDMI pipeline verified, UART functional           |
| 0.5     | Apr 2026 | Development   | Initial architecture and module design            |

---

**Project Ready for Deployment** ✅

All modules follow SystemVerilog best practices with proper naming conventions, clean synthesis, and complete documentation.
