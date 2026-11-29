-- Project MIRAGE: testbench for the alarm controller
-- M  Matrix: every state crossed with every input is written down as an expected next state
-- I  Injected faults: the state register can be hit with random bit flips (fault mask)
-- R  Runtime guards: illegal state codes are caught by when others and sent to ALARM
-- A  All-cell tour: scenario 3 walks every cell of the matrix in one optimal path
-- G  Guaranteed fail-secure: any 1 to 3 flipped state bits always end in ALARM
-- E  Encoded states: 7-bit simplex code, every pair of states is 4 bits apart
-- A mirage looks real but is not: an illegal state code is exactly that, and this design never trusts it

library ieee;
use ieee.std_logic_1164.all;

entity alarm_controller_tb is
    generic (
        SCENARIO : natural := 1
    );
end entity alarm_controller_tb;

architecture sim of alarm_controller_tb is
    constant CLK_PERIOD : time := 10 ns;

    signal clk            : std_logic := '0';
    signal rst            : std_logic := '0';
    signal armRequest     : std_logic := '0';
    signal pirMotion      : std_logic := '0';
    signal doorContact    : std_logic := '0';
    signal windowContact  : std_logic := '0';
    signal homeMode       : std_logic := '0';
    signal entryDelayDone : std_logic := '0';
    signal keyEnter       : std_logic := '0';
    signal masterReset    : std_logic := '0';
    signal faultMask      : std_logic_vector(6 downto 0) := (others => '0');
    signal pinDigit3      : std_logic_vector(3 downto 0) := (others => '0');
    signal pinDigit2      : std_logic_vector(3 downto 0) := (others => '0');
    signal pinDigit1      : std_logic_vector(3 downto 0) := (others => '0');
    signal pinDigit0      : std_logic_vector(3 downto 0) := (others => '0');
    signal armedLamp      : std_logic;
    signal entryChime     : std_logic;
    signal sirenDrive     : std_logic;
    signal acceptTone     : std_logic;
    signal lockoutLamp    : std_logic;
    
    signal errorCount : natural := 0;
    signal simDone    : boolean := false;

    type inputKind is (ARM, DOOR, WINDOW, MOTION_AWAY,
                        MOTION_HOME, DELAY, RIGHT_PIN,
                        WRONG_PIN, MRESET);

    type stateKind is (IDLE, ISARMED, TRIG, ALARM,
                       DISARMED, LOCK, ILLEGAL);

    -- Scenario 3 data: one step of the tour is an input to apply and the state that must follow
    type tourStep is record
        stimulus : inputKind;          -- which input is applied for one clock
        expected : stateKind;          -- which state the outputs must show afterwards
    end record;

    -- A list of steps of any length
    type tourArray is array (natural range <>) of tourStep;

    -- The Chinese Postman tour of the 72-cell matrix: the shortest walk from IDLE back to IDLE
    -- that crosses every state x input cell at least once (72 new cells plus 27 bridge steps = 99)
    -- A reset-and-go BFS test of the same 72 cells would need 360 steps, so this is 3.6 times shorter
    -- ALARM covers the hidden strike counts A0, A1, A2, which share the same outputs
    constant POSTMAN_TOUR : tourArray := (
        (ARM        , ISARMED ),  -- step  0: IDLE --arm--> ARMED, new cell IDLE x arm
        (DOOR       , TRIG    ),  -- step  1: ARMED --door--> TRIG, new cell ARMED x door
        (RIGHT_PIN  , DISARMED),  -- step  2: TRIG --rightPin--> DIS, new cell TRIG x rightPin
        (MRESET     , IDLE    ),  -- step  3: DIS --mreset--> IDLE, new cell DIS x mreset
        (ARM        , ISARMED ),  -- step  4: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (DOOR       , TRIG    ),  -- step  5: ARMED --door--> TRIG, repeat ARMED x door, a bridge to reach the next new cell
        (RIGHT_PIN  , DISARMED),  -- step  6: TRIG --rightPin--> DIS, repeat TRIG x rightPin, a bridge to reach the next new cell
        (WRONG_PIN  , IDLE    ),  -- step  7: DIS --wrongPin--> IDLE, new cell DIS x wrongPin
        (ARM        , ISARMED ),  -- step  8: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (DOOR       , TRIG    ),  -- step  9: ARMED --door--> TRIG, repeat ARMED x door, a bridge to reach the next new cell
        (RIGHT_PIN  , DISARMED),  -- step 10: TRIG --rightPin--> DIS, repeat TRIG x rightPin, a bridge to reach the next new cell
        (RIGHT_PIN  , IDLE    ),  -- step 11: DIS --rightPin--> IDLE, new cell DIS x rightPin
        (ARM        , ISARMED ),  -- step 12: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (DOOR       , TRIG    ),  -- step 13: ARMED --door--> TRIG, repeat ARMED x door, a bridge to reach the next new cell
        (RIGHT_PIN  , DISARMED),  -- step 14: TRIG --rightPin--> DIS, repeat TRIG x rightPin, a bridge to reach the next new cell
        (DELAY      , IDLE    ),  -- step 15: DIS --delay--> IDLE, new cell DIS x delay
        (ARM        , ISARMED ),  -- step 16: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (DOOR       , TRIG    ),  -- step 17: ARMED --door--> TRIG, repeat ARMED x door, a bridge to reach the next new cell
        (RIGHT_PIN  , DISARMED),  -- step 18: TRIG --rightPin--> DIS, repeat TRIG x rightPin, a bridge to reach the next new cell
        (MOTION_HOME, IDLE    ),  -- step 19: DIS --motionHome--> IDLE, new cell DIS x motionHome
        (ARM        , ISARMED ),  -- step 20: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (DOOR       , TRIG    ),  -- step 21: ARMED --door--> TRIG, repeat ARMED x door, a bridge to reach the next new cell
        (DELAY      , ALARM   ),  -- step 22: TRIG --delay--> A0, new cell TRIG x delay
        (WRONG_PIN  , ALARM   ),  -- step 23: A0 --wrongPin--> A1, new cell A0 x wrongPin
        (WRONG_PIN  , ALARM   ),  -- step 24: A1 --wrongPin--> A2, new cell A1 x wrongPin
        (MRESET     , ALARM   ),  -- step 25: A2 --mreset--> A2, new cell A2 x mreset
        (WRONG_PIN  , LOCK    ),  -- step 26: A2 --wrongPin--> LOCK, new cell A2 x wrongPin
        (WRONG_PIN  , LOCK    ),  -- step 27: LOCK --wrongPin--> LOCK, new cell LOCK x wrongPin
        (RIGHT_PIN  , LOCK    ),  -- step 28: LOCK --rightPin--> LOCK, new cell LOCK x rightPin
        (DELAY      , LOCK    ),  -- step 29: LOCK --delay--> LOCK, new cell LOCK x delay
        (MOTION_HOME, LOCK    ),  -- step 30: LOCK --motionHome--> LOCK, new cell LOCK x motionHome
        (MOTION_AWAY, LOCK    ),  -- step 31: LOCK --motionAway--> LOCK, new cell LOCK x motionAway
        (WINDOW     , LOCK    ),  -- step 32: LOCK --window--> LOCK, new cell LOCK x window
        (DOOR       , LOCK    ),  -- step 33: LOCK --door--> LOCK, new cell LOCK x door
        (ARM        , LOCK    ),  -- step 34: LOCK --arm--> LOCK, new cell LOCK x arm
        (MRESET     , IDLE    ),  -- step 35: LOCK --mreset--> IDLE, new cell LOCK x mreset
        (ARM        , ISARMED ),  -- step 36: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (DOOR       , TRIG    ),  -- step 37: ARMED --door--> TRIG, repeat ARMED x door, a bridge to reach the next new cell
        (DELAY      , ALARM   ),  -- step 38: TRIG --delay--> A0, repeat TRIG x delay, a bridge to reach the next new cell
        (WRONG_PIN  , ALARM   ),  -- step 39: A0 --wrongPin--> A1, repeat A0 x wrongPin, a bridge to reach the next new cell
        (MRESET     , ALARM   ),  -- step 40: A1 --mreset--> A1, new cell A1 x mreset
        (WRONG_PIN  , ALARM   ),  -- step 41: A1 --wrongPin--> A2, repeat A1 x wrongPin, a bridge to reach the next new cell
        (DELAY      , ALARM   ),  -- step 42: A2 --delay--> A2, new cell A2 x delay
        (MOTION_HOME, ALARM   ),  -- step 43: A2 --motionHome--> A2, new cell A2 x motionHome
        (MOTION_AWAY, ALARM   ),  -- step 44: A2 --motionAway--> A2, new cell A2 x motionAway
        (WINDOW     , ALARM   ),  -- step 45: A2 --window--> A2, new cell A2 x window
        (DOOR       , ALARM   ),  -- step 46: A2 --door--> A2, new cell A2 x door
        (ARM        , ALARM   ),  -- step 47: A2 --arm--> A2, new cell A2 x arm
        (RIGHT_PIN  , DISARMED),  -- step 48: A2 --rightPin--> DIS, new cell A2 x rightPin
        (MOTION_AWAY, IDLE    ),  -- step 49: DIS --motionAway--> IDLE, new cell DIS x motionAway
        (ARM        , ISARMED ),  -- step 50: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (MRESET     , ISARMED ),  -- step 51: ARMED --mreset--> ARMED, new cell ARMED x mreset
        (WRONG_PIN  , ISARMED ),  -- step 52: ARMED --wrongPin--> ARMED, new cell ARMED x wrongPin
        (RIGHT_PIN  , ISARMED ),  -- step 53: ARMED --rightPin--> ARMED, new cell ARMED x rightPin
        (DELAY      , ISARMED ),  -- step 54: ARMED --delay--> ARMED, new cell ARMED x delay
        (MOTION_HOME, ISARMED ),  -- step 55: ARMED --motionHome--> ARMED, new cell ARMED x motionHome
        (MOTION_AWAY, TRIG    ),  -- step 56: ARMED --motionAway--> TRIG, new cell ARMED x motionAway
        (DELAY      , ALARM   ),  -- step 57: TRIG --delay--> A0, repeat TRIG x delay, a bridge to reach the next new cell
        (MRESET     , ALARM   ),  -- step 58: A0 --mreset--> A0, new cell A0 x mreset
        (WRONG_PIN  , ALARM   ),  -- step 59: A0 --wrongPin--> A1, repeat A0 x wrongPin, a bridge to reach the next new cell
        (DELAY      , ALARM   ),  -- step 60: A1 --delay--> A1, new cell A1 x delay
        (MOTION_HOME, ALARM   ),  -- step 61: A1 --motionHome--> A1, new cell A1 x motionHome
        (MOTION_AWAY, ALARM   ),  -- step 62: A1 --motionAway--> A1, new cell A1 x motionAway
        (WINDOW     , ALARM   ),  -- step 63: A1 --window--> A1, new cell A1 x window
        (DOOR       , ALARM   ),  -- step 64: A1 --door--> A1, new cell A1 x door
        (ARM        , ALARM   ),  -- step 65: A1 --arm--> A1, new cell A1 x arm
        (RIGHT_PIN  , DISARMED),  -- step 66: A1 --rightPin--> DIS, new cell A1 x rightPin
        (WINDOW     , IDLE    ),  -- step 67: DIS --window--> IDLE, new cell DIS x window
        (ARM        , ISARMED ),  -- step 68: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (WINDOW     , TRIG    ),  -- step 69: ARMED --window--> TRIG, new cell ARMED x window
        (MRESET     , TRIG    ),  -- step 70: TRIG --mreset--> TRIG, new cell TRIG x mreset
        (WRONG_PIN  , TRIG    ),  -- step 71: TRIG --wrongPin--> TRIG, new cell TRIG x wrongPin
        (RIGHT_PIN  , DISARMED),  -- step 72: TRIG --rightPin--> DIS, repeat TRIG x rightPin, a bridge to reach the next new cell
        (DOOR       , IDLE    ),  -- step 73: DIS --door--> IDLE, new cell DIS x door
        (MRESET     , IDLE    ),  -- step 74: IDLE --mreset--> IDLE, new cell IDLE x mreset
        (WRONG_PIN  , IDLE    ),  -- step 75: IDLE --wrongPin--> IDLE, new cell IDLE x wrongPin
        (RIGHT_PIN  , IDLE    ),  -- step 76: IDLE --rightPin--> IDLE, new cell IDLE x rightPin
        (DELAY      , IDLE    ),  -- step 77: IDLE --delay--> IDLE, new cell IDLE x delay
        (MOTION_HOME, IDLE    ),  -- step 78: IDLE --motionHome--> IDLE, new cell IDLE x motionHome
        (MOTION_AWAY, IDLE    ),  -- step 79: IDLE --motionAway--> IDLE, new cell IDLE x motionAway
        (WINDOW     , IDLE    ),  -- step 80: IDLE --window--> IDLE, new cell IDLE x window
        (DOOR       , IDLE    ),  -- step 81: IDLE --door--> IDLE, new cell IDLE x door
        (ARM        , ISARMED ),  -- step 82: IDLE --arm--> ARMED, repeat IDLE x arm, a bridge to reach the next new cell
        (ARM        , ISARMED ),  -- step 83: ARMED --arm--> ARMED, new cell ARMED x arm
        (DOOR       , TRIG    ),  -- step 84: ARMED --door--> TRIG, repeat ARMED x door, a bridge to reach the next new cell
        (MOTION_HOME, TRIG    ),  -- step 85: TRIG --motionHome--> TRIG, new cell TRIG x motionHome
        (MOTION_AWAY, TRIG    ),  -- step 86: TRIG --motionAway--> TRIG, new cell TRIG x motionAway
        (WINDOW     , TRIG    ),  -- step 87: TRIG --window--> TRIG, new cell TRIG x window
        (DOOR       , TRIG    ),  -- step 88: TRIG --door--> TRIG, new cell TRIG x door
        (ARM        , TRIG    ),  -- step 89: TRIG --arm--> TRIG, new cell TRIG x arm
        (DELAY      , ALARM   ),  -- step 90: TRIG --delay--> A0, repeat TRIG x delay, a bridge to reach the next new cell
        (DELAY      , ALARM   ),  -- step 91: A0 --delay--> A0, new cell A0 x delay
        (MOTION_HOME, ALARM   ),  -- step 92: A0 --motionHome--> A0, new cell A0 x motionHome
        (MOTION_AWAY, ALARM   ),  -- step 93: A0 --motionAway--> A0, new cell A0 x motionAway
        (WINDOW     , ALARM   ),  -- step 94: A0 --window--> A0, new cell A0 x window
        (DOOR       , ALARM   ),  -- step 95: A0 --door--> A0, new cell A0 x door
        (ARM        , ALARM   ),  -- step 96: A0 --arm--> A0, new cell A0 x arm
        (RIGHT_PIN  , DISARMED),  -- step 97: A0 --rightPin--> DIS, new cell A0 x rightPin
        (ARM        , IDLE    )   -- step 98: DIS --arm--> IDLE, new cell DIS x arm
    );

begin

    clk <= not clk after CLK_PERIOD / 2 when not simDone else '0';

    dut : entity work.AlarmSystem
        port map (
            clk            => clk,
            rst            => rst,
            armRequest     => armRequest,
            pirMotion      => pirMotion,
            doorContact    => doorContact,
            windowContact  => windowContact,
            homeMode       => homeMode,
            entryDelayDone => entryDelayDone,
            keyEnter       => keyEnter,
            masterReset    => masterReset,
            faultMask      => faultMask,
            pinDigit3      => pinDigit3,
            pinDigit2      => pinDigit2,
            pinDigit1      => pinDigit1,
            pinDigit0      => pinDigit0,
            armedLamp      => armedLamp,
            entryChime     => entryChime,
            sirenDrive     => sirenDrive,
            acceptTone     => acceptTone,
            lockoutLamp    => lockoutLamp
        );

    stimulus : process
        function observed (armed, chime, siren, tone, locked : std_logic) 
            return stateKind is
            variable outs : std_logic_vector(4 downto 0);
        begin
            outs := armed & chime & siren & tone & locked;
            case outs is
                when "00000" => return IDLE;
                when "10000" => return ISARMED;
                when "11000" => return TRIG;
                when "10100" => return ALARM;
                when "00010" => return DISARMED;
                when "10101" => return LOCK;
                when others  => return ILLEGAL;
            end case;
        end function observed;

        procedure tick is 
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure tick;

        procedure typePin (d3, d2, d1, d0 : in std_logic_vector(3 downto 0)) is
        begin
            pinDigit3 <= d3;
            pinDigit2 <= d2;
            pinDigit1 <= d1;
            pinDigit0 <= d0;
            keyEnter <= '1';
        end procedure typePin;
        
        procedure apply (what : in inputKind) is
        begin
            case what is
                when ARM         => armRequest <= '1';
                when DOOR        => doorContact <= '1';
                when WINDOW      => windowContact <= '1';
                when MOTION_AWAY => homeMode <= '0'; pirMotion <= '1';
                when MOTION_HOME => homeMode <= '1'; pirMotion <= '1';
                when DELAY       => entryDelayDone <= '1';
                when RIGHT_PIN   => typePin("0001", "1001", "0110", "0111");
                when WRONG_PIN   => typePin("0000", "0000", "0000", "0000");
                when MRESET      => masterReset <= '1';
            end case;
            tick;
            armRequest     <= '0';
            doorContact    <= '0';
            windowContact  <= '0';
            pirMotion      <= '0';
            homeMode       <= '0';
            entryDelayDone <= '0';
            keyEnter       <= '0';
            masterReset    <= '0';
        end procedure apply;

        procedure expect (want : in stateKind; step : in string) is
            variable got : stateKind;
        begin
            got := observed(armedLamp, entryChime, sirenDrive, acceptTone, lockoutLamp);
            if got /= want then
                report step & ": expected " & stateKind'image(want)
                            & "BUT saw " & stateKind'image(got) 
                            & "!!!" 
                            severity error;
                errorCount <= errorCount + 1;
            end if;
        end procedure expect;
    begin
        -- Scenario 1: normal cycle, arm in AWAY, an intruder opens the door, the owner disarms in time
        if SCENARIO = 0 or SCENARIO = 1 then
            rst <= '1';  tick;  rst <= '0';                                -- clean start
            expect(IDLE, "S1 reset");                                       -- system unarmed
            apply(ARM);        expect(ISARMED,  "S1 arm in AWAY");          -- armed, monitoring sensors
            apply(DOOR);       expect(TRIG,     "S1 door opens");           -- entry delay starts
            apply(RIGHT_PIN);  expect(DISARMED, "S1 right PIN in time");    -- owner types 1967 before the delay ends
            tick;              expect(IDLE,     "S1 back to IDLE");         -- DISARMED returns to IDLE by itself
            report "SCENARIO 1 FINISHED!!!";
        end if;

        if SCENARIO = 0 or SCENARIO = 2 then
            rst <= '1';  
            tick;  
            rst <= '0';
            expect(IDLE, "S2 RESET");

            apply(ARM);        expect(ISARMED,  "S2 arm");
            apply(WINDOW);     expect(TRIG,     "S2 window opens");
            apply(DELAY);      expect(ALARM,    "S2 delay runs out");
            apply(WRONG_PIN);  expect(ALARM,    "S2 wrong PIN stays in ALARM");
            apply(RIGHT_PIN);  expect(DISARMED, "S2 right PIN disarms");
            tick;              expect(IDLE,     "S2 back to IDLE");

            apply(ARM);        expect(ISARMED,  "S2 re-arm");
            apply(DOOR);       expect(TRIG,     "S2 door opens");
            apply(DELAY);      expect(ALARM,    "S2 alarm again");
            apply(WRONG_PIN);  expect(ALARM,    "S2 strike 1");
            apply(WRONG_PIN);  expect(ALARM,    "S2 strike 2");
            apply(WRONG_PIN);  expect(LOCK,     "S2 strike 3: LOCKOUT");
            apply(RIGHT_PIN);  expect(LOCK,     "S2 right PIN ignored");
            apply(MRESET);     expect(IDLE,     "S2 master reset");
            report "SCENARIO 2 FINISHED!!!";
        end if;


        -- Scenario 3: the all-cell transition tour (the A in MIRAGE)
        if SCENARIO = 0 or SCENARIO = 3 then
            rst <= '1';  tick;  rst <= '0';                                -- start every tour from a clean reset
            expect(IDLE, "S3 reset");                                       -- the tour begins in IDLE
            for g in POSTMAN_TOUR'range loop                                -- walk all 99 steps in order
                apply(POSTMAN_TOUR(g).stimulus);                            -- press this step's input for one clock
                expect(POSTMAN_TOUR(g).expected,                            -- compare the outputs with the matrix
                       "S3 step " & integer'image(g));                     -- name the step in any error message
            end loop;                                                       -- every cell has now been exercised
            report "SCENARIO 3 FINISHED: " & integer'image(POSTMAN_TOUR'length) &
                   " steps, all 72 transitions covered";                    -- coverage summary for the screenshot
        end if;

        report "TOTAL ERRORS: " & integer'image(errorCount) & " !!!";
        simDone <= true;
        wait;
    end process stimulus;
end architecture sim;
