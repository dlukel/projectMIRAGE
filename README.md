<p align="center">
  <img src="assets/mirage-logo.svg" alt="Project MIRAGE" width="100%">
</p>

<p align="center">
  A home alarm controller that stays secure<br>even when its own state register is attacked.
</p>

<p align="center">
  <sub>CSEN 203 DIGITAL SYSTEMS&nbsp;&nbsp;&nbsp;AUB MEDITERRANEO&nbsp;&nbsp;&nbsp;FALL 2026</sub>
</p>

<br>

## The idea

Most alarm controllers trust their own flip-flops. MIRAGE does not. Every state is stored as a codeword that sits 4 bits away from every other state, so a glitch or a bad clock edge can never move the system into a different legal state. Anything the controller does not recognise sends it straight to the siren, or keeps it in lockout if it was already there.

The name is the verification method behind it.

| | Stands for | In the code |
|:-:|---|---|
| **M** | Matrix of every state and input | `MATRIX` in the testbench, one cell per state and input |
| **I** | Injected faults | `faultMask` flips state bits on purpose, the board's attack button drives it |
| **R** | Runtime guards on illegal states | `when others` in the controller |
| **A** | All-cell tour | scenario 3 walks every cell of the matrix in the fewest possible steps |
| **G** | Guaranteed fail-secure | 441 of 441 injected faults end in ALARM or LOCKOUT |
| **E** | Encoded states, 4 bits apart | 7-bit simplex code, see below |

<br>

## The state machine

<p align="center">
  <img src="assets/mirage-states.svg" alt="MIRAGE state diagram" width="100%">
</p>

The mode switch is read once, at the moment of arming. **HOME** ignores motion because people are inside. **AWAY** treats motion like an open door. The owner has 15 seconds in **TRIGGERED** to enter the PIN. After that the siren starts, and three wrong PINs in **ALARM** lock the system until the master reset.

<br>

## The encoding

<p align="center">
  <img src="assets/mirage-encoding.svg" alt="7-bit simplex state codes" width="100%">
</p>

The 7 states use 7 of the 8 codewords of the [7,3,4] simplex code. One codeword is still free for a future state.

<br>

## Get it running

**Simulate in seconds with GHDL**

```bash
git clone https://github.com/dlukel/projectMIRAGE
cd projectMIRAGE
ghdl -a --std=08 src/PinChecker.vhd src/AlarmController.vhd src/AlarmSystem.vhd tb/alarm_controller_tb.vhd
ghdl -e --std=08 alarm_controller_tb
ghdl -r --std=08 alarm_controller_tb -gSCENARIO=0
```

You should see every scenario finish, then `TOTAL ERRORS: 0` and `TESTBENCH PASSED` at the end. Pass `-gSCENARIO=1` up to `6` to run one scenario on its own.

**Open the full project in Vivado**

```bash
vivado -source vivado/create_project.tcl
```

The script builds the project for the Nexys A7-100T with every source, the pin constraints and the testbench already set up, and it loads the MIRAGE commands. Then type one of these in the Tcl console at the bottom of Vivado:

```tcl
mirage 3
mirage 0
peek 6 2us
```

`mirage N` runs scenario N to the end with the state, the strike count and the lock flag already on the waveform, so `mirage 3` is the postman tour and `mirage 0` runs all six. Scenarios 5 and 6 take a long time to the end, so `peek 6 2us` shows only the first 2 us of scenario 6. If you open the project again later from the Vivado start page, load the commands first with

```tcl
source [file join [get_property DIRECTORY [current_project]] .. mirage.tcl]
```

**Generate Bitstream** builds the board version.

<br>

## On the board

| Control | Does |
|---|---|
| `SW3` to `SW0` | PIN digit, press `BTNC` after each one |
| `SW4` | door contact |
| `SW5` | window contact |
| `SW6` | motion sensor |
| `SW7` | mode, up for HOME, down for AWAY |
| `BTNU` | arm |
| `BTND` | master reset, the only way out of lockout |
| `BTNL` | attack: flips random state bits to show the fail-secure logic |
| `CPU_RESET` | power-on reset |

| Output | Shows |
|---|---|
| `LED0` | armed |
| `LED1` | entry chime |
| `LED2` | siren |
| `LED3` | PIN accepted |
| `LED4` | lockout |
| `LED5` | HOME mode |
| 7-segment | state and PIN progress in words, `CALL` in lockout |
| audio jack | chime and two-tone siren |

<br>

## Inside the repository

```
src/          the design
  AlarmController.vhd    the state machine
  AlarmSystem.vhd        controller plus PIN checker, the unit the testbench drives
  BoardTop.vhd           everything wired to the Nexys A7 pins
  PinChecker.vhd         plain PIN compare
  MaskedPinChecker.vhd   PIN compare hidden behind a random mask
  PinEntry.vhd           collects four digits from the switches
  EntryTimer.vhd         the 15 second entry delay
  Synchronizer.vhd       two flip-flops against metastability
  Debouncer.vhd          10 ms filter for the buttons
  EdgeDetector.vhd       one clock pulse per press
  RingOscillator.vhd     free-running inverter ring, the raw noise
  TemperatureBit.vhd     least significant bit of the on-chip temperature sensor
  EntropySource.vhd      3, 5 and 7 stage rings mixed with the temperature bit
  LFSR16.vhd             spreads the entropy into a 16-bit random word
  FaultInjector.vhd      turns an attack press into up to 3 flipped state bits
  SevenSegment.vhd       the 8-digit display
  ToneGenerator.vhd      chime and siren on the audio jack
tb/
  alarm_controller_tb.vhd    scenarios 1, 2 and 3 and the tour builder
constraints/
  BoardTop.xdc           pin map for the Nexys A7-100T
vivado/
  create_project.tcl     one command Vivado setup
docs/
  extension-build-log.pdf    build log of the HOME and AWAY extension
  group_extension_fsm.vhd    the first version of the two-mode machine
```

<br>

## Contributing

**Branches.** `main` holds the version we submit. Each of us works on a personal branch and brings it into `main` only after the checks below pass.

**Before you push**, run all scenarios and confirm:

1. `TOTAL ERRORS: 0 !!!`
2. scenario 3 still reports every transition covered
3. no two state codes are less than 4 bits apart
4. `when others` still ends in ALARM or LOCKOUT

**Adding a state** takes four edits, and the tour takes care of itself.

1. Give it the free codeword `1101001`. If that is taken, the code has to grow first.
2. In `AlarmController.vhd`, add the constant and a `case` branch with its outputs.
3. In the testbench, add it to `modelState` with a row in `MATRIX`, then teach `shows` and `observed` its outputs.
4. Run scenario 3. The testbench rebuilds the shortest tour from the new matrix on its own.

**Adding a scenario.** Copy the shape of scenario 2: reset, then pairs of `apply(...)` and `expect(...)`. Every step names what it checks, so a failure tells you exactly where it broke.

**Commits** are short, lowercase and say what changed, for example `split armed into home and away, mode is read when arming`.

<br>

<p align="center"><sub>Built and verified on the Digilent Nexys A7-100T.</sub></p>
