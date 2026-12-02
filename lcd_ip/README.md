# LCD IP Testbench

## Overview

`LCD_IP.sv` implements the timing and control logic for an HD44780U-compatible
16x2 character LCD interface. The testbench, `lcd_ip_tb.sv`, should be compiled
with the DUT as SystemVerilog.

The IP handles LCD power-on initialization, character transfers, display
clearing, display on/off control, and cursor positioning for the two display
lines. It provides a ready/valid-style interface to the upstream logic, such
as the `LCD_16x2_driver` that supplies individual characters from strings.

## DUT Interface

The `LCD_IP` module uses the following inputs and outputs:

| Signal | Direction | Width | Description |
|---|---|---:|---|
| `CLK` | Input | 1 | System clock. |
| `RST` | Input | 1 | Synchronous, active-high reset. Restarts the LCD initialization sequence. |
| `DISPLAY_CLEAR` | Input | 1 | Requests that the LCD display be cleared. A pulse is remembered until the command can be issued. |
| `DISPLAY_ON` | Input | 1 | Selects whether the LCD display should be on or off. |
| `DATA` | Input | 8 | Character byte to write to the LCD. |
| `DATA_VALID` | Input | 1 | Indicates that `DATA` and its associated control information are valid. |
| `DATA_SOL` | Input | 2 | Indicates the start of a display line: bit 0 selects line 1 and bit 1 selects line 2. |
| `DATA_RDY` | Output | 1 | Indicates that the IP is ready to accept a character. |
| `LCD_RS` | Output | 1 | LCD register select. Low selects an instruction; high selects character data. |
| `LCD_E` | Output | 1 | LCD enable strobe. |
| `LCD_DB` | Output | 8 | Eight-bit LCD data/instruction bus. |

A character is accepted when `DATA_VALID` and `DATA_RDY` are both high at the
active clock edge. The upstream logic should hold the character and its
associated `DATA_SOL` information stable until the transfer is accepted.
`DATA_RDY` is deasserted while the IP performs the required LCD operation and
is asserted again when another character can be accepted.

`DATA_SOL[0]` requests the beginning of line 1, while `DATA_SOL[1]` requests
the beginning of line 2. When neither bit is set, the IP continues from its
current cursor position. The controller tracks the 16-character line length
and moves to the other line when the current line wraps.

## LCD Operation

### Initialization

After reset, the controller waits for the LCD power-on delay and then sends
the initialization instructions required by the LCD. Character data is not
accepted until initialization is complete.

The `US_CYC` parameter sets the number of system-clock cycles per microsecond
and defaults to 50. This default is appropriate for a 50 MHz clock. If the
system clock frequency changes, update `US_CYC` to match it.

### Character Transfers

The controller accepts one character at a time through `DATA` and
`DATA_VALID`. It uses `DATA_RDY` to indicate when the next character can be
accepted. When a character begins a line, the controller first sends the
appropriate DDRAM address command and then sends the character byte.

### Display Control

- `DISPLAY_CLEAR` requests the LCD clear-display command. The request is
  retained if it occurs while the controller is busy.
- `DISPLAY_ON` controls the display on/off state. The controller sends the
  corresponding instruction when the requested state differs from the
  currently applied state.
- The clear-display operation uses a longer execution wait than an ordinary
  instruction or character write.

## Testbench

Compile `LCD_IP.sv` and `lcd_ip_tb.sv` together as SystemVerilog. The
testbench should drive the DUT through its external ports and check the
resulting LCD bus activity and handshake behavior.

Useful behaviors to verify include:

- Reset and completion of the LCD initialization sequence.
- `DATA_RDY` remaining low during initialization and active transfers.
- Character acceptance only when `DATA_VALID` and `DATA_RDY` are both high.
- Correct `LCD_RS`, `LCD_E`, and `LCD_DB` behavior for instruction and data
  transfers.
- Writing characters at the start of line 1 and line 2.
- Cursor progression and line wrapping after 16 characters.
- `DISPLAY_CLEAR` requests, including a request made while the controller is
  busy.
- Turning the display on and off through `DISPLAY_ON`.
- Correct handling of reset during operation.

The exact test cases, pass/fail messages, timeout values, and any additional
testbench parameters should be documented here once they are confirmed in
`lcd_ip_tb.sv`. They are intentionally not specified in this README because
the testbench source was not included with the uploaded README.

## Running the Simulation

The following commands assume ModelSim/QuestaSim is installed and `vlib`,
`vlog`, and `vsim` are available on your PATH.

From the `LCD_IP` directory, compile the design and testbench:

```text
vlib work
vlog -sv LCD_IP.sv lcd_ip_tb.sv
```

Run the testbench in command-line mode:

```text
vsim -c work.lcd_ip_tb -do "run -all; quit -f"
```

To open the simulation GUI:

```text
vsim work.lcd_ip_tb
```

In GUI mode, run the simulation with:

```text
run -all
```

If the testbench module has a different declared name, replace `lcd_ip_tb`
in the `vsim` command with the actual module name.

## Launch Script

If the project includes a PowerShell launcher named `run_script.ps1`, run it
from the `LCD_IP` directory:

```powershell
.un_script.ps1
```

To launch the GUI, if supported by the script:

```powershell
.un_script.ps1 -gui
```

If PowerShell blocks the script, the execution-policy change below applies
only to the current PowerShell session:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
.un_script.ps1
```

The exact launcher options and output-file locations depend on the contents
of `run_script.ps1`. Confirm those details against the script before relying
on them.

## Debugging

For waveform-based debugging, inspect at least:

- Inputs: `CLK`, `RST`, `DISPLAY_CLEAR`, `DISPLAY_ON`, `DATA`,
  `DATA_VALID`, and `DATA_SOL`.
- Handshake: `DATA_RDY`.
- LCD interface: `LCD_RS`, `LCD_E`, and `LCD_DB`.

Check that `LCD_RS` and `LCD_DB` are stable around the `LCD_E` pulse, that
`LCD_E` has the expected setup/high/hold timing, and that `DATA_RDY` does not
indicate availability while the controller is still executing a command or
character transfer.

For manual compilation, remove or close any existing simulation using the
`work` library before recreating it.
