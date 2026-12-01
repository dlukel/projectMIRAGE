-- Here we have the AlarmSystem, the top of our design that the testbench drives
-- it just wires the PinChecker into the AlarmController so they work as one unit

library ieee;
use ieee.std_logic_1164.all;

entity AlarmSystem is
    port (
        -- same clock and reset as the controller
        clk            : in  std_logic;
        rst            : in  std_logic;

        -- these go straight through to the controller
        armRequest     : in  std_logic;
        pirMotion      : in  std_logic;
        doorContact    : in  std_logic;
        windowContact  : in  std_logic;
        homeMode       : in  std_logic;
        entryDelayDone : in  std_logic;

        -- pressed once to submit the PIN
        keyEnter       : in  std_logic;
        masterReset    : in  std_logic;

        -- fault test hook, all 0 unless we are testing
        faultMask      : in  std_logic_vector(6 downto 0);

        -- the four digits the user types, each one in BCD, digit 3 is the first one
        pinDigit3      : in  std_logic_vector(3 downto 0);
        pinDigit2      : in  std_logic_vector(3 downto 0);
        pinDigit1      : in  std_logic_vector(3 downto 0);
        pinDigit0      : in  std_logic_vector(3 downto 0);

        -- the six outputs of the alarm
        armedLamp      : out std_logic;
        homeLamp       : out std_logic;
        entryChime     : out std_logic;
        sirenDrive     : out std_logic;
        acceptTone     : out std_logic;
        lockoutLamp    : out std_logic
    );
end entity AlarmSystem;

architecture Structural of AlarmSystem is
    -- the whole PIN as one 16 bit word
    signal typedPin : std_logic_vector(15 downto 0);

    -- the two answers coming out of the checker
    signal pinOk    : std_logic;
    signal pinBad   : std_logic;
begin
    -- glue the four digits together for the checker
    typedPin <= pinDigit3 & pinDigit2 & pinDigit1 & pinDigit0;

    -- the PinChecker set for the group version, 4 digits and the PIN 1967
    -- 0001 is 1, 1001 is 9, 0110 is 6 and 0111 is 7
    checker : entity work.PinChecker
        generic map (N_DIGITS => 4, STORED_PIN => B"0001_1001_0110_0111")
        port map (
            keyEnter    => keyEnter,
            typedPin    => typedPin,
            pinAccepted => pinOk,
            pinRejected => pinBad
        );

    -- the controller only gets accepted or rejected and never the digits
    controller : entity work.AlarmController
        port map (
            clk            => clk,
            rst            => rst,
            armRequest     => armRequest,
            pirMotion      => pirMotion,
            doorContact    => doorContact,
            windowContact  => windowContact,
            homeMode       => homeMode,
            entryDelayDone => entryDelayDone,
            pinAccepted    => pinOk,
            pinRejected    => pinBad,
            masterReset    => masterReset,
            faultMask      => faultMask,
            armedLamp      => armedLamp,
            homeLamp       => homeLamp,
            entryChime     => entryChime,
            sirenDrive     => sirenDrive,
            acceptTone     => acceptTone,
            lockoutLamp    => lockoutLamp,

            -- the state code is only needed on the board so here we leave it open
            stateOut       => open
        );

end architecture Structural;
