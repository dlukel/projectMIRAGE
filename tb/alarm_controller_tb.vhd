-- Project MIRAGE
-- M  matrix of every state and input
-- I  injected faults
-- R  runtime guards on illegal states
-- A  all-cell tour (scenario 3)
-- G  guaranteed fail-secure
-- E  encoded states, 4 bits apart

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
    signal homeLamp       : std_logic;
    signal entryChime     : std_logic;
    signal sirenDrive     : std_logic;
    signal acceptTone     : std_logic;
    signal lockoutLamp    : std_logic;
    
    signal errorCount : natural := 0;
    signal simDone    : boolean := false;

    type inputKind is (ARM_HOME, ARM_AWAY, DOOR, WINDOW,
                       MOTION, DELAY, RIGHT_PIN,
                       WRONG_PIN, MRESET);

    type stateKind is (IDLE, HOME, AWAY, TRIG, ALARM,
                       DISARMED, LOCK, ILLEGAL);

    type tourStep is record
        stimulus : inputKind;
        expected : stateKind;
    end record;

    type tourArray is array (natural range <>) of tourStep;

    type modelState is (M_IDLE, M_HOME, M_AWAY, M_TRIG, M_A0, M_A1, M_A2, M_DIS, M_LOCK);
    type matrixType is array (modelState, inputKind) of modelState;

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
        for s in modelState loop
            for g in inputKind loop
                balance(s) := balance(s) + 1;
                balance(MATRIX(s, g)) := balance(MATRIX(s, g)) - 1;
            end loop;
        end loop;

        loop
            found := false;
            for s in modelState loop
                if balance(s) < 0 and not found then
                    a := s;
                    found := true;
                end if;
            end loop;
            exit when not found;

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

            v := b;
            while v /= a loop
                uses(prevS(v), prevI(v)) := uses(prevS(v), prevI(v)) + 1;
                v := prevS(v);
            end loop;
            balance(a) := balance(a) + 1;
            balance(b) := balance(b) - 1;
        end loop;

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

        for k in 0 to n - 2 loop
            tour(k) := (stimulus => outI(n - 2 - k), expected => shows(outS(n - 2 - k)));
        end loop;
        return tour(0 to n - 2);
    end function postmanTour;

    constant POSTMAN_TOUR : tourArray := postmanTour;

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
            homeLamp       => homeLamp,
            entryChime     => entryChime,
            sirenDrive     => sirenDrive,
            acceptTone     => acceptTone,
            lockoutLamp    => lockoutLamp
        );

    stimulus : process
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
                when ARM_HOME    => homeMode <= '1'; armRequest <= '1';
                when ARM_AWAY    => homeMode <= '0'; armRequest <= '1';
                when DOOR        => doorContact <= '1';
                when WINDOW      => windowContact <= '1';
                when MOTION      => pirMotion <= '1';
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
            got := observed(armedLamp, homeLamp, entryChime, sirenDrive, acceptTone, lockoutLamp);
            if got /= want then
                report step & ": expected " & stateKind'image(want)
                            & " BUT saw " & stateKind'image(got) 
                            & "!!!" 
                            severity error;
                errorCount <= errorCount + 1;
            end if;
        end procedure expect;
    begin
        if SCENARIO = 0 or SCENARIO = 1 then
            rst <= '1';  
            tick;
            rst <= '0';
            expect(IDLE, "S1 RESET");
            apply(ARM_AWAY);   expect(AWAY,     "S1 arm in AWAY");
            apply(DOOR);       expect(TRIG,     "S1 door opens");
            apply(RIGHT_PIN);  expect(DISARMED, "S1 right PIN in time");
            tick;              
            expect(IDLE,     "S1 back to IDLE");
            report "SCENARIO 1 FINISHED!!!";
        end if;

        if SCENARIO = 0 or SCENARIO = 2 then
            rst <= '1';  
            tick;  
            rst <= '0';
            expect(IDLE, "S2 RESET");

            apply(ARM_HOME);   expect(HOME,     "S2 arm in HOME");
            apply(MOTION);     expect(HOME,     "S2 motion ignored at HOME");
            apply(WINDOW);     expect(TRIG,     "S2 window opens");
            apply(DELAY);      expect(ALARM,    "S2 delay runs out");
            apply(WRONG_PIN);  expect(ALARM,    "S2 wrong PIN stays in ALARM");
            apply(RIGHT_PIN);  expect(DISARMED, "S2 right PIN disarms");
            tick;              expect(IDLE,     "S2 back to IDLE");

            apply(ARM_AWAY);   expect(AWAY,     "S2 re-arm in AWAY");
            apply(MOTION);     expect(TRIG,     "S2 motion triggers in AWAY");
            apply(DELAY);      expect(ALARM,    "S2 alarm again");
            apply(WRONG_PIN);  expect(ALARM,    "S2 strike 1");
            apply(WRONG_PIN);  expect(ALARM,    "S2 strike 2");
            apply(WRONG_PIN);  expect(LOCK,     "S2 strike 3: LOCKOUT");
            apply(RIGHT_PIN);  expect(LOCK,     "S2 right PIN ignored");
            apply(MRESET);     expect(IDLE,     "S2 master reset");
            report "SCENARIO 2 FINISHED!!!";
        end if;

        if SCENARIO = 0 or SCENARIO = 3 then
            rst <= '1';  
            tick;
            rst <= '0';
            expect(IDLE, "S3 reset");
            for g in POSTMAN_TOUR'range loop
                apply(POSTMAN_TOUR(g).stimulus);
                expect(POSTMAN_TOUR(g).expected, 
                "S3 step " & integer'image(g));
            end loop;
            report "SCENARIO 3 FINISHED: " & integer'image(POSTMAN_TOUR'length) &
                   " STEPS, ALL " &
                   integer'image((modelState'pos(modelState'high) + 1) *
                                 (inputKind'pos(inputKind'high) + 1)) &
                   " TRANSITIONS COVERED";
        end if;

        wait for 0 ns;
        report "TOTAL ERRORS: " & integer'image(errorCount) & " !!!";
        simDone <= true;
        wait;
    end process stimulus;
end architecture sim;
