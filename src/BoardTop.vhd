library ieee;
use ieee.std_logic_1164.all;

entity BoardTop is
    port (
        clk      : in  std_logic;
        cpuReset : in  std_logic;
        sw       : in  std_logic_vector(15 downto 0);
        btnC     : in  std_logic;
        btnU     : in  std_logic;
        btnD     : in  std_logic;
        btnL     : in  std_logic;
        btnR     : in  std_logic;
        led      : out std_logic_vector(15 downto 0);
        seg      : out std_logic_vector(6 downto 0);
        an       : out std_logic_vector(7 downto 0);
        audPwm   : out std_logic;
        audSd    : out std_logic
    );
end entity BoardTop;

architecture Structural of BoardTop is
    signal rst          : std_logic;

    signal enterSync    : std_logic;
    signal enterClean   : std_logic;
    signal enterPulse   : std_logic;

    signal armSync      : std_logic;
    signal armClean     : std_logic;
    signal armPulse     : std_logic;

    signal resetSync    : std_logic;
    signal resetClean   : std_logic;
    signal resetPulse   : std_logic;

    signal attackSync   : std_logic;
    signal attackClean  : std_logic;
    signal attackPulse  : std_logic;

    signal typedPin     : std_logic_vector(15 downto 0);
    signal keyEnter     : std_logic;
    signal digitCount   : integer range 0 to 4;

    signal tempSample   : std_logic;
    signal entropyBit   : std_logic;
    signal randomWord   : std_logic_vector(15 downto 0);

    signal pinOk        : std_logic;
    signal pinBad       : std_logic;

    signal doorSync     : std_logic;
    signal windowSync   : std_logic;
    signal motionSync   : std_logic;
    signal homeSync     : std_logic;

    signal entryChime     : std_logic;
    signal entryDelayDone : std_logic;
    signal faultMask      : std_logic_vector(6 downto 0);
    signal armedLamp      : std_logic;
    signal homeLamp       : std_logic;
    signal sirenDrive     : std_logic;
    signal acceptTone     : std_logic;
    signal lockoutLamp    : std_logic;
    signal stateCode      : std_logic_vector(6 downto 0);
    signal pinWindowShut  : std_logic;

begin
    -- CPU RESET on the Nexys is active low so we flip it into our rst
    -- the ONE input we never pass through a synchronizer, and since rst also clears LOCKOUT
    -- on a real install this button would sit behind a key
    rst <= not cpuReset;

    enterSyncU : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => btnC,
            syncOut => enterSync
        );

    enterDebU : entity work.Debouncer
        port map (
            clk   => clk,
            rst   => rst,
            noisy => enterSync,
            clean => enterClean
        );

    enterEdgeU : entity work.EdgeDetector
        port map (
            clk         => clk,
            cleaned     => enterClean,
            edgeCleaned => enterPulse
        );

    armSyncU : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => btnU,
            syncOut => armSync
        );

    armDebU : entity work.Debouncer
        port map (
            clk   => clk,
            rst   => rst,
            noisy => armSync,
            clean => armClean
        );

    armEdgeU : entity work.EdgeDetector
        port map (
            clk         => clk,
            cleaned     => armClean,
            edgeCleaned => armPulse
        );

    resetSyncU : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => btnD,
            syncOut => resetSync
        );

    resetDebU : entity work.Debouncer
        port map (
            clk   => clk,
            rst   => rst,
            noisy => resetSync,
            clean => resetClean
        );

    resetEdgeU : entity work.EdgeDetector
        port map (
            clk         => clk,
            cleaned     => resetClean,
            edgeCleaned => resetPulse
        );

    attackSyncU : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => btnL,
            syncOut => attackSync
        );

    attackDebU : entity work.Debouncer
        port map (
            clk   => clk,
            rst   => rst,
            noisy => attackSync,
            clean => attackClean
        );

    attackEdgeU : entity work.EdgeDetector
        port map (
            clk         => clk,
            cleaned     => attackClean,
            edgeCleaned => attackPulse
        );

    pinEntryU : entity work.PinEntry
        port map (
            clk        => clk,
            rst        => rst,
            digitIn    => sw(3 downto 0),
            digitEnter => enterPulse,
            clearEntry => pinWindowShut,
            typedPin   => typedPin,
            keyEnter   => keyEnter,
            digitCount => digitCount
        );

    temperatureU : entity work.TemperatureBit
        port map (
            clk     => clk,
            tempBit => tempSample
        );

    entropyU : entity work.EntropySource
        port map (
            clk        => clk,
            enable     => '1',
            tempBit    => tempSample,
            entropyBit => entropyBit
        );

    lfsrU : entity work.LFSR16
        port map (
            clk        => clk,
            rst        => rst,
            entropyIn  => entropyBit,
            randomWord => randomWord
        );

    checkerU : entity work.MaskedPinChecker
        port map (
            keyEnter    => keyEnter,
            typedPin    => typedPin,
            mask        => randomWord,
            pinAccepted => pinOk,
            pinRejected => pinBad
        );

    doorSyncU : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => sw(4),
            syncOut => doorSync
        );

    windowSyncU : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => sw(5),
            syncOut => windowSync
        );

    motionSyncU : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => sw(6),
            syncOut => motionSync
        );

    homeSyncU : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => sw(7),
            syncOut => homeSync
        );

    timerU : entity work.EntryTimer
        port map (
            clk    => clk,
            rst    => rst,
            enable => entryChime,
            done   => entryDelayDone
        );

    faultU : entity work.FaultInjector
        port map (
            clk        => clk,
            rst        => rst,
            attack     => attackPulse,
            randomWord => randomWord,
            faultMask  => faultMask
        );

    controllerU : entity work.AlarmController
        port map (
            clk            => clk,
            rst            => rst,
            armRequest     => armPulse,
            pirMotion      => motionSync,
            doorContact    => doorSync,
            windowContact  => windowSync,
            homeMode       => homeSync,
            entryDelayDone => entryDelayDone,
            pinAccepted    => pinOk,
            pinRejected    => pinBad,
            masterReset    => resetPulse,
            faultMask      => faultMask,
            armedLamp      => armedLamp,
            homeLamp       => homeLamp,
            entryChime     => entryChime,
            sirenDrive     => sirenDrive,
            acceptTone     => acceptTone,
            lockoutLamp    => lockoutLamp,
            stateOut       => stateCode
        );

    displayU : entity work.SevenSegment
        port map (
            clk        => clk,
            rst        => rst,
            stateCode  => stateCode,
            homeMode   => homeSync,
            digitCount => digitCount,
            lockout    => lockoutLamp,
            segments   => seg,
            anodes     => an
        );

    toneU : entity work.ToneGenerator
        port map (
            clk      => clk,
            rst      => rst,
            sirenOn  => sirenDrive,
            chimeOn  => entryChime,
            audioOut => audPwm
        );

    -- the keypad only listens while the chime or the siren is on, so digits typed while idle
    -- or armed are thrown away and cannot sit there waiting for the next attempt
    pinWindowShut <= not (entryChime or sirenDrive);

    audSd <= '1';

    led(0) <= armedLamp;
    led(1) <= entryChime;
    led(2) <= sirenDrive;
    led(3) <= acceptTone;
    led(4) <= lockoutLamp;
    led(5) <= homeLamp;
    led(15 downto 6) <= (others => '0');

end architecture Structural;
