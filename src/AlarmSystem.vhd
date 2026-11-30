library ieee;
use ieee.std_logic_1164.all;

entity AlarmSystem is
    port (
        clk            : in  std_logic;
        rst            : in  std_logic;
        armRequest     : in  std_logic;
        pirMotion      : in  std_logic;
        doorContact    : in  std_logic;
        windowContact  : in  std_logic;
        homeMode       : in  std_logic;
        entryDelayDone : in  std_logic;
        keyEnter       : in  std_logic;
        masterReset    : in  std_logic;
        faultMask      : in  std_logic_vector(6 downto 0);
        pinDigit3      : in  std_logic_vector(3 downto 0);
        pinDigit2      : in  std_logic_vector(3 downto 0);
        pinDigit1      : in  std_logic_vector(3 downto 0);
        pinDigit0      : in  std_logic_vector(3 downto 0);
        armedLamp      : out std_logic;
        homeLamp       : out std_logic;
        entryChime     : out std_logic;
        sirenDrive     : out std_logic;
        acceptTone     : out std_logic;
        lockoutLamp    : out std_logic
    );
end entity AlarmSystem;

architecture Structural of AlarmSystem is
    signal typedPin : std_logic_vector(15 downto 0);
    signal pinOk    : std_logic;
    signal pinBad   : std_logic;
begin
    typedPin <= pinDigit3 & pinDigit2 & pinDigit1 & pinDigit0;

    checker : entity work.pinChecker
        generic map (N_DIGITS => 4, STORED_PIN => B"0001_1001_0110_0111")
        port map (
            keyEnter    => keyEnter,
            typedPin    => typedPin,
            pinAccepted => pinOk,
            pinRejected => pinBad
        );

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
            stateOut       => open
        );

end architecture Structural;
