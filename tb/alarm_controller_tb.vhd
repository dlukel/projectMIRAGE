-- Project MIRAGE
-- M  matrix of every state and input
-- I  injected faults (scenarios 4 and 6)
-- R  runtime guards on illegal states
-- A  all cell tour (scenario 3)
-- G  guaranteed fail secure
-- E  encoded states, 4 bits apart
--
-- Our self checking testbench for the AlarmSystem, it does not look inside the design
-- after each input we read the six outputs, work out the state and compare it with the one we expect,
-- any mismatch gets reported with its step name && counted
--
-- scenario 1   the normal cycle
-- scenario 2   wrong PINs, LOCKOUT and the master reset
-- scenario 3   the tour, each state and input pair of the matrix at least once
-- scenario 4   faults on the state register and the corner cases nobody presses by hand
-- scenario 5   all input combinations at once, from each state
-- scenario 6   scenario 5 again with all 1 to 3 bit faults on top
--
-- use "run all", the full run is about 17.7 ms of sim time (1 to 4 alone => 1416 ns)

library ieee;
use ieee.std_logic_1164.all;

entity alarm_controller_tb is
    generic (
        -- 1 to 6 runs one scenario, 0 (the default) runs them all back to back
        SCENARIO : natural := 0
    );
end entity alarm_controller_tb;

architecture sim of alarm_controller_tb is
    -- 100 MHz like the board
    constant CLK_PERIOD : time := 10 ns;

    -- every input starts at 0, nothing moves until we drive it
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

    -- the outputs we watch
    signal armedLamp      : std_logic;
    signal homeLamp       : std_logic;
    signal entryChime     : std_logic;
    signal sirenDrive     : std_logic;
    signal acceptTone     : std_logic;
    signal lockoutLamp    : std_logic;

    -- failed checks land here, it HAS to end at 0
    signal errorCount : natural := 0;

    -- stops the clock at the end so the simulation ends by itself
    signal simDone    : boolean := false;

    -- the nine single events we can press in one clock
    type inputKind is (ARM_HOME, ARM_AWAY, DOOR, WINDOW,
                       MOTION, DELAY, RIGHT_PIN,
                       WRONG_PIN, MRESET);

    -- what we can read off the outputs, ILLEGAL is a mix no legal state ever shows
    type stateKind is (IDLE, HOME, AWAY, TRIG, ALARM,
                       DISARMED, LOCK, ILLEGAL);

    -- one tour step = an input && the state we expect right after it
    type tourStep is record
        stimulus : inputKind;
        expected : stateKind;
    end record;

    type tourArray is array (natural range <>) of tourStep;

    -- our model of the spec, ALARM split by strikes into A0 A1 A2
    -- since a wrong PIN with 2 strikes => LOCKOUT but with 0 or 1 it stays in ALARM
    type modelState is (M_IDLE, M_HOME, M_AWAY, M_TRIG, M_A0, M_A1, M_A2, M_DIS, M_LOCK);
    type matrixType is array (modelState, inputKind) of modelState;

    -- THE MATRIX, the spec as 9 states x 9 inputs = 81 cells
    -- each cell gives the next state, others => we stay where we are
    constant MATRIX : matrixType := (
        M_IDLE  => (ARM_HOME => M_HOME, ARM_AWAY => M_AWAY, others => M_IDLE),
        M_HOME  => (DOOR | WINDOW => M_TRIG, others => M_HOME),
        M_AWAY  => (DOOR | WINDOW | MOTION => M_TRIG, others => M_AWAY),
        M_TRIG  => (DELAY => M_A0, RIGHT_PIN => M_DIS, others => M_TRIG),
        M_A0    => (RIGHT_PIN => M_DIS, WRONG_PIN => M_A1, others => M_A0),
        M_A1    => (RIGHT_PIN => M_DIS, WRONG_PIN => M_A2, others => M_A1),
        M_A2    => (RIGHT_PIN => M_DIS, WRONG_PIN => M_LOCK, others => M_A2),
        M_DIS   => (others => M_IDLE),
        M_LOCK  => (MRESET => M_IDLE, others => M_LOCK)
    );

    -- the "MORFI" of each model state from outside, A0 A1 A2 all look like ALARM
    function shows (m : modelState) return stateKind is
    begin
        case m is
            when M_IDLE              => return IDLE;
            when M_HOME              => return HOME;
            when M_AWAY              => return AWAY;
            when M_TRIG              => return TRIG;
            when M_A0 | M_A1 | M_A2  => return ALARM;
            when M_DIS               => return DISARMED;
            when M_LOCK              => return LOCK;
        end case;
    end function shows;

    -- WHAT IS WITH THE NAME MIRAGE? :) YOU MIGHT BE ASKING, the answer starts right below
    --
    -- THE POSTMAN TOUR, the testbench BUILDS it itself before the simulation even starts
    -- one walk through the matrix that uses EVERY CELL AT LEAST ONCE in the fewest steps
    -- for our matrix => 105 steps, 81 cells + 24 steps to get between them (387 if we reset each time)
    --
    -- finding that walk is the directed Chinese Postman problem, solved by Edmonds && Johnson in 1973
    -- (Matching, Euler tours and the Chinese postman, Mathematical Programming 5)
    -- our pairing below is greedy and greedy is not optimal in general,
    -- so we checked separately that 105 is the minimum for this matrix
    -- nothing is written by hand, change the spec and the tour rebuilds itself
    function postmanTour return tourArray is
        type useTable   is array (modelState, inputKind) of natural;
        type balTable   is array (modelState) of integer;
        type stateList  is array (0 to 255) of modelState;
        type inputList  is array (0 to 255) of inputKind;
        type seenTable  is array (modelState) of boolean;
        type fromState  is array (modelState) of modelState;
        type fromInput  is array (modelState) of inputKind;
        variable uses    : useTable := (others => (others => 1));
        variable balance : balTable := (others => 0);
        variable queue   : stateList;
        variable head, tail : natural;
        variable seen    : seenTable;
        variable prevS   : fromState;
        variable prevI   : fromInput;
        variable a, b, v : modelState;
        variable found   : boolean;
        variable stackS  : stateList;
        variable stackI  : inputList;
        variable sp      : natural;
        variable outS    : stateList;
        variable outI    : inputList;
        variable n       : natural := 0;
        variable tour    : tourArray(0 to 255);
    begin
        -- THE BASIS OF THE ALGO IS THE ABSTRACTION OF ARROWS
        -- every cell = one arrow from a state to its next state, so we count arrows in && out per state
        -- more in than out => we will need extra steps to leave that state again
        for s in modelState loop
            for g in inputKind loop
                balance(s) := balance(s) + 1;
                balance(MATRIX(s, g)) := balance(MATRIX(s, g)) - 1;
            end loop;
        end loop;

        -- we keep pairing a state short of arrows out with the nearest one that has too many
        -- and walk between them, until arrows in = arrows out everywhere
        loop
            found := false;
            for s in modelState loop
                if balance(s) < 0 and not found then
                    a := s;
                    found := true;
                end if;
            end loop;
            exit when not found;

            -- CLASSIC BFS for the shortest path between the two
            seen := (others => false);
            seen(a) := true;
            queue(0) := a;
            head := 0;
            tail := 1;
            found := false;
            while head < tail and not found loop
                v := queue(head);
                head := head + 1;
                if balance(v) > 0 then
                    b := v;
                    found := true;
                else
                    for g in inputKind loop
                        if not seen(MATRIX(v, g)) then
                            seen(MATRIX(v, g)) := true;
                            prevS(MATRIX(v, g)) := v;
                            prevI(MATRIX(v, g)) := g;
                            queue(tail) := MATRIX(v, g);
                            tail := tail + 1;
                        end if;
                    end loop;
                end if;
            end loop;

            -- each arrow on that path => used one more time
            v := b;
            while v /= a loop
                uses(prevS(v), prevI(v)) := uses(prevS(v), prevI(v)) + 1;
                v := prevS(v);
            end loop;
            balance(a) := balance(a) + 1;
            balance(b) := balance(b) - 1;
        end loop;

        -- Hierholzer (1873), once in = out everywhere one circuit through every arrow exists
        -- we follow unused arrows on a stack && pop a state out when it has none left,
        -- the small loops get stitched into one big circuit starting from IDLE
        stackS(0) := M_IDLE;
        stackI(0) := ARM_HOME;
        sp := 1;
        while sp > 0 loop
            v := stackS(sp - 1);
            found := false;
            for g in inputKind loop
                if uses(v, g) > 0 and not found then
                    uses(v, g) := uses(v, g) - 1;
                    stackS(sp) := MATRIX(v, g);
                    stackI(sp) := g;
                    sp := sp + 1;
                    found := true;
                end if;
            end loop;
            if not found then
                sp := sp - 1;
                outS(n) := stackS(sp);
                outI(n) := stackI(sp);
                n := n + 1;
            end if;
        end loop;

        -- BY NATURE THE CIRCUIT COMES OUT BACKWARDS from the stack, so we flip it
        for k in 0 to n - 2 loop
            tour(k) := (stimulus => outI(n - 2 - k), expected => shows(outS(n - 2 - k)));
        end loop;
        return tour(0 to n - 2);
    end function postmanTour;

    -- built once, at elaboration
    constant POSTMAN_TOUR : tourArray := postmanTour;

begin

    -- 100 MHz clock until simDone
    clk <= not clk after CLK_PERIOD / 2 when not simDone;

    -- the design under test, LET'S GO LET'S TEST LET'S DO IT!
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
            homeLamp       => homeLamp,
            entryChime     => entryChime,
            sirenDrive     => sirenDrive,
            acceptTone     => acceptTone,
            lockoutLamp    => lockoutLamp
        );

    stimulus : process

        -- picks the next near miss wrong PIN, each one is a single digit away from 1967
        variable wrongCount : natural := 0;

        -- the cells scenario 3 drove
        type coverTable is array (modelState, inputKind) of boolean;
        variable covered : coverTable := (others => (others => false));
        variable mState  : modelState := M_IDLE;
        variable cells   : natural := 0;

        -- scratch for scenarios 5 and 6
        variable caseCount, failCount, needed, afterStrikes, weight : natural := 0;
        variable nextM    : modelState;
        variable wantKind : stateKind;
        variable maskBits : std_logic_vector(6 downto 0);
        variable illegalQuiet : boolean;

        -- the six outputs => the state we are in
        -- works because every legal state got its own output pattern (an illegal code looks like ALARM)
        function observed (armed, homeLit, chime, siren, tone, locked : std_logic)
            return stateKind is
            variable outs : std_logic_vector(5 downto 0);
        begin
            outs := armed & homeLit & chime & siren & tone & locked;
            case outs is
                when "000000" => return IDLE;
                when "110000" => return HOME;
                when "100000" => return AWAY;
                when "101000" => return TRIG;
                when "100100" => return ALARM;
                when "000010" => return DISARMED;
                when "100101" => return LOCK;
                when others  => return ILLEGAL;
            end case;
        end function observed;

        -- edge + 1 ns, so whatever we change sits still for 9 ns before the next edge, no racing the clock
        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure tick;

        -- four digits + enter, with enter dropped for 2 ns first
        -- so two PINs in a row are two real presses and not one long one
        procedure typePin (d3, d2, d1, d0 : in std_logic_vector(3 downto 0)) is
        begin
            keyEnter <= '0';
            wait for 2 ns;
            pinDigit3 <= d3;
            pinDigit2 <= d2;
            pinDigit1 <= d1;
            pinDigit0 <= d0;
            keyEnter <= '1';
        end procedure typePin;

        -- one event for one clock, then everything is released
        procedure apply (what : in inputKind) is
        begin
            case what is
                when ARM_HOME    => homeMode <= '1'; armRequest <= '1';
                when ARM_AWAY    => homeMode <= '0'; armRequest <= '1';
                when DOOR        => doorContact <= '1';
                when WINDOW      => windowContact <= '1';
                when MOTION      => pirMotion <= '1';
                when DELAY       => entryDelayDone <= '1';

                -- 1967 is right, the wrong ones are each ONE digit off
                -- so a checker that skips a digit gets caught
                when RIGHT_PIN   => typePin("0001", "1001", "0110", "0111");
                when WRONG_PIN   =>
                    case wrongCount mod 4 is
                        when 0      => typePin("0001", "1001", "0110", "1000");  -- 1968
                        when 1      => typePin("0001", "1001", "0111", "0111");  -- 1977
                        when 2      => typePin("0001", "0000", "0110", "0111");  -- 1067
                        when others => typePin("0010", "1001", "0110", "0111");  -- 2967
                    end case;
                    wrongCount := wrongCount + 1;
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

        -- seen vs wanted, if they differ we report the step name && count it
        procedure expect (want : in stateKind; step : in string) is
            variable got : stateKind;
        begin
            got := observed(armedLamp, homeLamp, entryChime, sirenDrive, acceptTone, lockoutLamp);
            if got /= want then
                report step & ": expected " & stateKind'image(want)
                            & " but saw " & stateKind'image(got)
                            severity error;
                errorCount <= errorCount + 1;
            end if;
        end procedure expect;

        -- where the spec sends a model state when a full input vector lands in one clock
        -- bits 0 arm  1 motion  2 door  3 window  4 homeMode  5 delay  6 master reset
        -- pin 0 => no PIN, 1 => the right one, 2 => a wrong one
        function specNext (m : modelState; v : natural; pin : natural) return modelState is
            function isSet (n : natural) return boolean is
            begin
                return (v / 2**n) mod 2 = 1;
            end function isSet;
        begin
            case m is
                when M_IDLE =>
                    if isSet(0) and isSet(4) then return M_HOME;
                    elsif isSet(0) then return M_AWAY; end if;
                when M_HOME =>
                    if isSet(2) or isSet(3) then return M_TRIG; end if;
                when M_AWAY =>
                    if isSet(1) or isSet(2) or isSet(3) then return M_TRIG; end if;
                when M_TRIG =>
                    if pin = 1 then return M_DIS;
                    elsif isSet(5) then return M_A0; end if;
                when M_A0 =>
                    if pin = 1 then return M_DIS; elsif pin = 2 then return M_A1; end if;
                when M_A1 =>
                    if pin = 1 then return M_DIS; elsif pin = 2 then return M_A2; end if;
                when M_A2 =>
                    if pin = 1 then return M_DIS; elsif pin = 2 then return M_LOCK; end if;
                when M_DIS =>
                    return M_IDLE;
                when M_LOCK =>
                    if isSet(6) then return M_IDLE; end if;
            end case;
            return m;
        end function specNext;

        -- the strikes behind each model state, the counter never shows on the outputs
        function strikesOf (m : modelState) return natural is
        begin
            case m is
                when M_A1           => return 1;
                when M_A2 | M_LOCK  => return 2;
                when others         => return 0;
            end case;
        end function strikesOf;

        -- reset, then walk to any model state one event at a time
        procedure reach (m : in modelState) is
        begin
            rst <= '1';
            tick;
            rst <= '0';
            case m is
                when M_IDLE => null;
                when M_HOME => apply(ARM_HOME);
                when M_AWAY => apply(ARM_AWAY);
                when M_TRIG => apply(ARM_AWAY); apply(MOTION);
                when M_A0   => apply(ARM_AWAY); apply(MOTION); apply(DELAY);
                when M_A1   => apply(ARM_AWAY); apply(MOTION); apply(DELAY); apply(WRONG_PIN);
                when M_A2   => apply(ARM_AWAY); apply(MOTION); apply(DELAY); apply(WRONG_PIN); apply(WRONG_PIN);
                when M_DIS  => apply(ARM_AWAY); apply(MOTION); apply(RIGHT_PIN);
                when M_LOCK => apply(ARM_AWAY); apply(MOTION); apply(DELAY);
                               apply(WRONG_PIN); apply(WRONG_PIN); apply(WRONG_PIN);
            end case;
        end procedure reach;

        -- a full input vector && a fault mask for one clock
        procedure applyVector (v : in natural; pin : in natural; mask : in std_logic_vector(6 downto 0)) is
            variable bits : std_logic_vector(6 downto 0);
        begin
            for g in 0 to 6 loop
                if (v / 2**g) mod 2 = 1 then bits(g) := '1'; else bits(g) := '0'; end if;
            end loop;
            armRequest     <= bits(0);
            pirMotion      <= bits(1);
            doorContact    <= bits(2);
            windowContact  <= bits(3);
            homeMode       <= bits(4);
            entryDelayDone <= bits(5);
            masterReset    <= bits(6);
            faultMask      <= mask;
            if pin = 1 then
                typePin("0001", "1001", "0110", "0111");
            elsif pin = 2 then
                typePin("0001", "1001", "0110", "1000");
            end if;
            tick;
            armRequest <= '0'; pirMotion <= '0'; doorContact <= '0'; windowContact <= '0';
            homeMode <= '0'; entryDelayDone <= '0'; masterReset <= '0'; keyEnter <= '0';
            faultMask <= (others => '0');
        end procedure applyVector;

        -- wrong PINs until LOCKOUT, how many it takes tells us the hidden strike count
        procedure wrongPinsToLock (count : out natural) is
            variable c : natural := 0;
        begin
            while observed(armedLamp, homeLamp, entryChime, sirenDrive, acceptTone, lockoutLamp) /= LOCK
                  and c < 4 loop
                apply(WRONG_PIN);
                c := c + 1;
            end loop;
            count := c;
        end procedure wrongPinsToLock;

        -- rst high for one clock, back to IDLE
        procedure resetDut is
        begin
            rst <= '1';
            tick;
            rst <= '0';
        end procedure resetDut;

        -- one clock of faultMask on the state register, then clean again
        procedure hit (mask : in std_logic_vector(6 downto 0)) is
        begin
            faultMask <= mask;
            tick;
            faultMask <= (others => '0');
        end procedure hit;

    begin
        -- SCENARIO 1, the normal cycle
        -- arm in AWAY, door opens, right PIN in time => back to IDLE
        if SCENARIO = 0 or SCENARIO = 1 then
            resetDut;           expect(IDLE,      "S1 reset");

            apply(ARM_AWAY);    expect(AWAY,      "S1 arm in AWAY");
            apply(DOOR);        expect(TRIG,      "S1 door opens");
            apply(RIGHT_PIN);   expect(DISARMED,  "S1 right PIN in time");
            tick;               expect(IDLE,      "S1 back to IDLE");

            report "SCENARIO 1 FINISHED";
        end if;

        -- SCENARIO 2, failed authentication
        -- in HOME one wrong PIN then the right one,
        -- in AWAY three wrong PINs => LOCKOUT, and only the master reset gets us out
        if SCENARIO = 0 or SCENARIO = 2 then
            resetDut;           expect(IDLE,      "S2 reset");

            apply(ARM_HOME);    expect(HOME,      "S2 arm in HOME");
            apply(MOTION);      expect(HOME,      "S2 motion ignored at HOME");
            apply(WINDOW);      expect(TRIG,      "S2 window opens");
            apply(DELAY);       expect(ALARM,     "S2 delay runs out");
            apply(WRONG_PIN);   expect(ALARM,     "S2 wrong PIN stays in ALARM");
            apply(RIGHT_PIN);   expect(DISARMED,  "S2 right PIN disarms");
            tick;               expect(IDLE,      "S2 back to IDLE");

            -- second half, now we go for LOCKOUT
            apply(ARM_AWAY);    expect(AWAY,      "S2 re-arm in AWAY");
            apply(MOTION);      expect(TRIG,      "S2 motion triggers in AWAY");
            apply(DELAY);       expect(ALARM,     "S2 alarm again");

            apply(WRONG_PIN);   expect(ALARM,     "S2 strike 1");
            apply(WRONG_PIN);   expect(ALARM,     "S2 strike 2");
            apply(WRONG_PIN);   expect(LOCK,      "S2 strike 3, LOCKOUT");

            apply(RIGHT_PIN);   expect(LOCK,      "S2 right PIN ignored");
            apply(MRESET);      expect(IDLE,      "S2 master reset");

            report "SCENARIO 2 FINISHED";
        end if;

        -- SCENARIO 3, the all cell tour
        -- the stuff nobody thinks of, an arm command in LOCKOUT || a door while unarmed,
        -- all 81 cells driven && checked
        if SCENARIO = 0 or SCENARIO = 3 then
            resetDut;           expect(IDLE,      "S3 reset");

            mState := M_IDLE;
            for g in POSTMAN_TOUR'range loop
                covered(mState, POSTMAN_TOUR(g).stimulus) := true;
                mState := MATRIX(mState, POSTMAN_TOUR(g).stimulus);
                apply(POSTMAN_TOUR(g).stimulus);
                expect(POSTMAN_TOUR(g).expected, "S3 step " & integer'image(g));
            end loop;

            -- we count the cells we drove instead of trusting the size of the matrix
            for s in modelState loop
                for g in inputKind loop
                    if covered(s, g) then
                        cells := cells + 1;
                    end if;
                end loop;
            end loop;
            report "SCENARIO 3 FINISHED: " & integer'image(POSTMAN_TOUR'length) &
                   " STEPS, " & integer'image(cells) & " OF " &
                   integer'image((modelState'pos(modelState'high) + 1) *
                                 (inputKind'pos(inputKind'high) + 1)) &
                   " CELLS COVERED";
        end if;

        -- SCENARIO 4, faults and corner cases
        -- faultMask flips state bits like a glitch || an attack would
        -- the big one => a fault on the SAME edge as the third wrong PIN must still lock us out
        -- (that exact case broke our first lock flag), then rst in LOCKOUT,
        -- the mode switch moved after arming and the PIN arriving with the end of the delay
        if SCENARIO = 0 or SCENARIO = 4 then
            resetDut;           expect(IDLE,      "S4 reset");

            -- 1 bit fault in IDLE => illegal code, and the siren is already on
            hit("0000001");     expect(ALARM,     "S4 1 bit fault in IDLE shows ALARM");

            -- next edge the decoder takes it to ALARM, not back to an unlocked state
            tick;               expect(ALARM,     "S4 illegal code goes to ALARM");

            apply(WRONG_PIN);   expect(ALARM,     "S4 strike 1");
            apply(WRONG_PIN);   expect(ALARM,     "S4 strike 2");

            -- third wrong PIN && a 3 bit fault on the same edge
            faultMask <= "0000111";
            apply(WRONG_PIN);   faultMask <= (others => '0');
            tick;               expect(LOCK,      "S4 fault on the lockout edge stays locked");

            -- 2 bit fault while locked out => straight back to LOCKOUT
            hit("0110000");
            tick;               expect(LOCK,      "S4 fault in LOCKOUT stays locked");
            apply(RIGHT_PIN);   expect(LOCK,      "S4 right PIN still ignored");

            -- rst is the power on reset, it clears LOCKOUT too
            resetDut;           expect(IDLE,      "S4 rst clears LOCKOUT");

            -- the mode is read at arming, moving the switch to HOME later changes nothing
            apply(ARM_AWAY);    expect(AWAY,      "S4 arm in AWAY");
            homeMode <= '1';
            apply(MOTION);      expect(TRIG,      "S4 switch moved after arming, motion still counts");

            -- right PIN && end of the delay in the same clock, the PIN wins
            entryDelayDone <= '1';
            apply(RIGHT_PIN);   expect(DISARMED,  "S4 PIN beats the delay in the same clock");
            tick;               expect(IDLE,      "S4 back to IDLE");

            report "SCENARIO 4 FINISHED";
        end if;

        -- SCENARIO 5, every input vector at once
        -- the tour presses one input per clock, here we press ALL 128 switch combinations together
        -- with no PIN || the right one || a wrong one, from each of the 9 model states
        -- 9 x 384 = 3456 cases, next state && strikes checked against specNext,
        -- so the priority between inputs is proven and not assumed
        if SCENARIO = 0 or SCENARIO = 5 then
            caseCount := 0;
            failCount := 0;
            for m in modelState loop
                for pin in 0 to 2 loop
                    for v in 0 to 127 loop
                        reach(m);
                        nextM := specNext(m, v, pin);
                        applyVector(v, pin, "0000000");
                        caseCount := caseCount + 1;
                        if observed(armedLamp, homeLamp, entryChime, sirenDrive, acceptTone, lockoutLamp)
                           /= shows(nextM) then
                            failCount := failCount + 1;
                            if failCount <= 5 then
                                report "S5 from " & modelState'image(m) & " vector " & integer'image(v)
                                       & " pin " & integer'image(pin) & ": expected "
                                       & stateKind'image(shows(nextM)) severity error;
                            end if;
                        elsif nextM = M_A0 or nextM = M_A1 or nextM = M_A2 then
                            wrongPinsToLock(needed);
                            if needed /= 3 - strikesOf(nextM) then
                                failCount := failCount + 1;
                                if failCount <= 5 then
                                    report "S5 strike count wrong from " & modelState'image(m)
                                           & " vector " & integer'image(v) severity error;
                                end if;
                            end if;
                        end if;
                    end loop;
                end loop;
            end loop;
            errorCount <= errorCount + failCount;
            tick;
            report "SCENARIO 5 FINISHED: " & integer'image(caseCount) & " INPUT VECTORS, "
                   & integer'image(failCount) & " WRONG";
        end if;

        -- SCENARIO 6, all faults on all vectors
        -- the same 3456 cases with each of the 63 masks of 1 to 3 bits hitting the register on that edge
        -- 3456 x 63 = 217728 cases (vector 0 without a PIN => a fault in a quiet state)
        -- spec heading to LOCKOUT => we must end in LOCKOUT, anything else => ALARM,
        -- and NO fault may give a strike back
        if SCENARIO = 0 or SCENARIO = 6 then
            caseCount := 0;
            failCount := 0;
            for m in modelState loop
                for pin in 0 to 2 loop
                    for v in 0 to 127 loop
                        nextM := specNext(m, v, pin);
                        if m = M_A0 and pin = 2 then
                            afterStrikes := 1;
                        elsif m = M_A1 and pin = 2 then
                            afterStrikes := 2;
                        elsif m = M_IDLE or m = M_DIS then
                            afterStrikes := 0;
                        else
                            afterStrikes := strikesOf(m);
                        end if;
                        for mask in 1 to 127 loop
                            weight := 0;
                            for g in 0 to 6 loop
                                weight := weight + (mask / 2**g) mod 2;
                            end loop;
                            if weight <= 3 then
                                reach(m);
                                for g in 0 to 6 loop
                                    if (mask / 2**g) mod 2 = 1 then maskBits(g) := '1'; else maskBits(g) := '0'; end if;
                                end loop;
                                applyVector(v, pin, maskBits);

                                -- right after the hit the register holds an illegal code => siren already on,
                                -- one edge later the decoder has to land
                                caseCount := caseCount + 1;
                                illegalQuiet := observed(armedLamp, homeLamp, entryChime, sirenDrive,
                                                         acceptTone, lockoutLamp) /= ALARM;
                                tick;
                                if nextM = M_LOCK then wantKind := LOCK; else wantKind := ALARM; end if;
                                if illegalQuiet or
                                   observed(armedLamp, homeLamp, entryChime, sirenDrive, acceptTone, lockoutLamp)
                                   /= wantKind then
                                    failCount := failCount + 1;
                                    if failCount <= 5 then
                                        report "S6 insecure from " & modelState'image(m) & " vector "
                                               & integer'image(v) & " pin " & integer'image(pin)
                                               & " mask " & integer'image(mask) severity error;
                                    end if;
                                elsif wantKind = ALARM then
                                    wrongPinsToLock(needed);
                                    if needed /= 3 - afterStrikes then
                                        failCount := failCount + 1;
                                        if failCount <= 5 then
                                            report "S6 fault changed the strikes from " & modelState'image(m)
                                                   & " mask " & integer'image(mask) severity error;
                                        end if;
                                    end if;
                                end if;
                            end if;
                        end loop;
                    end loop;
                end loop;
            end loop;
            errorCount <= errorCount + failCount;
            tick;
            report "SCENARIO 6 FINISHED: " & integer'image(caseCount) & " FAULTS, "
                   & integer'image(failCount) & " INSECURE";
        end if;

        -- one delta so the last errorCount update shows up before we print it
        wait for 0 ns;
        report "TOTAL ERRORS: " & integer'image(errorCount);

        assert errorCount = 0 report "TESTBENCH FAILED" severity failure;
        report "TESTBENCH PASSED";
        simDone <= true;
        wait;
    end process stimulus;
end architecture sim;
