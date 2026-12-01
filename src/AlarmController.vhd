-- Here we have the Moore state machine AlarmController, THE CORE OF THE M.I.R.A.G.E. ALARM
-- we have 7 states and each one is stored as a 7 bit simplex code
-- THE BEAUTIFUL NICE TRICK HERE IS THAT ANY TWO CODES DIFFER IN EXACTLY 4 BITS
-- SO WHAT DO WE ACHIEVE WITH THIS SUPERIOR DESIGN OVER A PURE BINARY OR ONE HOT ENCODING?
-- a fault in our embedded system, which is expected in this kind of system, a glitch
-- or radiation or someone attacking it, that flips 1 to 3 bits ALWAYS lands on an illegal code
-- and NEVER on another real state, so an intruder can never flip us from ALARM into DISARMED
-- every illegal code is caught by when others and sent to ALARM or LOCKOUT
-- so the controller always fails into the secure side
-- AND LATER ON THE BOARD WE THROW ENTROPY IN THE GAME, ring oscillators and the temperature
-- sensor mixed into an LFSR so the attack button flips random bits and we show this live

library ieee;
use ieee.std_logic_1164.all;

entity AlarmController is
    port (
        -- 100 MHz clock and the synchronous reset back to IDLE
        clk            : in  std_logic;
        rst            : in  std_logic;

        -- arm command, the mode switch decides HOME or AWAY
        armRequest     : in  std_logic;

        -- the three sensors, motion and door and window
        pirMotion      : in  std_logic;
        doorContact    : in  std_logic;
        windowContact  : in  std_logic;

        -- mode at arming, 1 is HOME and 0 is AWAY
        homeMode       : in  std_logic;

        -- end of the entry delay, a control signal and NOT a real timer
        -- as the spec we have in our hands asks, so the state machine stays independent of time
        entryDelayDone : in  std_logic;

        -- the results we get from the PinChecker
        -- THE CONTROLLER NEVER SEES THE DIGITS, only accepted or rejected
        pinAccepted    : in  std_logic;
        pinRejected    : in  std_logic;

        -- the user's way out of LOCKOUT, the down button on the board (rst also clears it)
        masterReset    : in  std_logic;

        -- the test hook to see the trick with the simplex encoding we introduced
        -- each 1 flips that bit of the state register, all 0 in normal use
        faultMask      : in  std_logic_vector(6 downto 0);

        -- the lamps and the tones we are using for the MIRAGE alarm
        armedLamp      : out std_logic;
        homeLamp       : out std_logic;
        entryChime     : out std_logic;
        sirenDrive     : out std_logic;
        acceptTone     : out std_logic;
        lockoutLamp    : out std_logic;

        -- the state code so the board displays the state on the seven segment
        stateOut       : out std_logic_vector(6 downto 0)
    );
end entity AlarmController;

architecture RTL of AlarmController is
    -- the 7 state codes, any two differ in 4 bits
    subtype stateCode is std_logic_vector(6 downto 0);
    constant IDLE      : stateCode := "0000000";
    constant ARMED_HOME : stateCode := "0001111";
    constant ARMED_AWAY : stateCode := "1100110";
    constant TRIGGERED : stateCode := "0110011";
    constant ALARM     : stateCode := "0111100";
    constant DISARMED  : stateCode := "1010101";
    constant LOCKOUT   : stateCode := "1011010";

    -- the state register, 7 flip flops starting in IDLE
    signal currentState : stateCode := IDLE;

    -- where we go on the next edge
    signal nextState    : stateCode;

    -- we stop Vivado from renumbering our states into one hot or anything else
    -- because these codes are the safety feature
    attribute fsm_encoding : string;
    attribute fsm_encoding of currentState : signal is "none";

    -- wrong PINs in ALARM counted 0 to 2, the third one => straight to LOCKOUT
    -- 2 bits wide, so even if an upset ever pushed it to 3 the >= 2 test below still locks us out
    signal strikeCount  :   integer range 0 to 2;

    -- remembers we reached LOCKOUT, a fault alone cannot get us out
    signal lockLatch    :   std_logic := '0';

    begin
        -- the state register, loads nextState on the rising edge
        -- rst => IDLE, and faultMask flips bits only while we test faults
        stateRegister : process (clk)
        begin
            if rising_edge(clk) then
                if rst = '1' then
                    currentState <= IDLE;
                else
                    currentState <= nextState xor faultMask;
                end if;
            end if;
        end process stateRegister;

        -- strike counter, cleared only in IDLE || DISARMED || by rst
        -- not by leaving ALARM, so a glitch cannot hand an intruder fresh attempts
        strikeCounter : process (clk)
        begin
            if rising_edge(clk) then
                if rst = '1' then
                    strikeCount <= 0;
                elsif currentState = IDLE or currentState = DISARMED then
                    strikeCount <= 0;

                -- wrong PIN in ALARM adds a strike
                elsif currentState = ALARM and pinRejected = '1' and strikeCount < 2 then
                    strikeCount <= strikeCount + 1;
                end if;
            end if;
        end process strikeCounter;

        -- lock flag, set on the SAME edge that enters LOCKOUT => we look at nextState
        -- our first version read currentState and was one clock late, a fault on that exact edge
        -- escaped to ALARM and gave the intruder a 4th attempt, we caught it injecting faults and fixed it
        -- cleared only by the master reset || rst
        lockMemory : process (clk)
        begin
            if rising_edge(clk) then
                if rst = '1' then
                    lockLatch <= '0';
                elsif currentState = LOCKOUT and masterReset = '1' then
                    lockLatch <= '0';
                elsif nextState = LOCKOUT then
                    lockLatch <= '1';
                end if;
            end if;
        end process lockMemory;

        -- next state logic, pure combinational, where we go on the next edge
        nextStateLogic : process (currentState, armRequest, entryDelayDone,
                                  pinAccepted, pinRejected, masterReset, strikeCount,
                                  pirMotion, doorContact, windowContact, homeMode, lockLatch)
        begin
            -- by default we stay where we are
            nextState <= currentState;
            case currentState is
                -- IDLE, unarmed and waiting for the arm command
                when IDLE =>

                    -- switch on HOME so only the door and the window are watched
                    if armRequest = '1' and homeMode = '1' then
                        nextState <= ARMED_HOME;

                    -- switch on AWAY so all three sensors are watched
                    elsif armRequest = '1' then
                        nextState <= ARMED_AWAY;
                    end if;

                -- ARMED_HOME, people are inside so motion is ignored
                when ARMED_HOME =>

                    -- door or window opens and the entry delay starts
                    if doorContact = '1' or windowContact = '1' then
                        nextState <= TRIGGERED;
                    end if;

                -- ARMED_AWAY, nobody home so all three sensors count
                when ARMED_AWAY =>

                    -- door or window or motion starts the entry delay
                    if doorContact = '1' or windowContact = '1' or pirMotion = '1' then
                        nextState <= TRIGGERED;
                    end if;

                -- TRIGGERED, the entry delay is running and the owner can still disarm
                when TRIGGERED =>

                    -- correct PIN in time so we disarm before the siren
                    if pinAccepted = '1' then
                        nextState <= DISARMED;

                    -- delay over and no correct PIN so the alarm goes off
                    elsif entryDelayDone = '1' then
                        nextState <= ALARM;
                    end if;

                -- ALARM, siren on and we wait for the correct PIN
                when ALARM =>

                    -- correct PIN so we disarm
                    if pinAccepted = '1' then
                        nextState <= DISARMED;

                    -- two strikes already && another wrong PIN => LOCKOUT (>= 2 also covers a corrupted 3)
                    elsif pinRejected = '1' and strikeCount >= 2 then
                        nextState <= LOCKOUT;
                    end if;

                -- LOCKOUT ignores even the correct PIN, only the master reset (or rst) gets us out
                when LOCKOUT =>

                    -- master reset sends us back to IDLE
                    if masterReset = '1' then
                        nextState <= IDLE;
                    end if;

                -- DISARMED, PIN accepted, one clock here and back to IDLE
                when DISARMED =>
                    nextState <= IDLE;

                -- others = an illegal code, reachable through a fault and nothing else
                -- locked before => LOCKOUT, otherwise => ALARM
                when others =>
                    if lockLatch = '1' then
                        nextState <= LOCKOUT;
                    else
                        nextState <= ALARM;
                    end if;
            end case;
        end process nextStateLogic;

        -- output logic, Moore, the outputs follow the current state alone
        outputLogic : process (currentState)
        begin
            -- everything starts at 0 and each state turns on its own outputs
            armedLamp   <= '0';
            entryChime  <= '0';
            sirenDrive  <= '0';
            acceptTone  <= '0';
            lockoutLamp <= '0';
            homeLamp    <= '0';

            case currentState is
                -- everything is off
                when IDLE =>
                    null;

                -- armed lamp and HOME lamp
                when ARMED_HOME =>
                    armedLamp <= '1';
                    homeLamp <= '1';

                -- armed lamp only
                when ARMED_AWAY =>
                    armedLamp <= '1';

                -- armed lamp and the entry chime
                when TRIGGERED =>
                    armedLamp <= '1';
                    entryChime <= '1';

                -- accept tone for one clock
                when DISARMED =>
                    acceptTone <= '1';

                -- armed lamp and siren
                when ALARM =>
                    armedLamp <= '1';
                    sirenDrive <= '1';

                -- armed lamp, siren and the lockout lamp
                when LOCKOUT =>
                    armedLamp <= '1';
                    sirenDrive <= '1';
                    lockoutLamp <= '1';

                -- illegal code looks like ALARM so the siren is on
                when others =>
                    armedLamp <= '1';
                    sirenDrive <= '1';
            end case;
        end process outputLogic;

    -- state code out to our seven segment display
    stateOut <= currentState;

end architecture RTL;
