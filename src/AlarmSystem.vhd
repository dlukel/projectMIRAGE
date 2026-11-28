library ieee;
use ieee.std_logic_1164.all;

entity AlarmSystem is
    port (
        clk            : in  std_logic;
        rst            : in  std_logic;
        armRequest     : in  std_logic;
        pirMotion      : in  std_logic;
        entryDelayDone : in  std_logic;
        keyEnter       : in  std_logic;
        masterReset    : in  std_logic;
        pinDigitHi     : in  std_logic_vector(3 downto 0);
        pinDigitLo     : in  std_logic_vector(3 downto 0);
        armedLamp      : out std_logic;
        entryChime     : out std_logic;
        sirenDrive     : out std_logic;
        acceptTone     : out std_logic;
        lockoutLamp    : out std_logic
    );
end entity AlarmSystem;

architecture Structural of AlarmSystem is
    signal typedPin : std_logic_vector(7 downto 0);
    signal pinOk    : std_logic;
    signal pinBad   : std_logic;
begin
    typedPin <= pinDigitHi & pinDigitLo;

    checker : entity work.pinChecker
        generic map (N_DIGITS => 2, STORED_PIN => "01000111")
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
            entryDelayDone => entryDelayDone,
            pinAccepted    => pinOk,
            pinRejected    => pinBad,
            masterReset    => masterReset,
            armedLamp      => armedLamp,
            entryChime     => entryChime,
            sirenDrive     => sirenDrive,
            acceptTone     => acceptTone,
            lockoutLamp    => lockoutLamp
        );
end architecture Structural;
