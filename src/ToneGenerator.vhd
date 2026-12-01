library ieee;
use ieee.std_logic_1164.all;

entity ToneGenerator is
    generic(
        CLOCK_RATE       : positive := 100_000_000;
        WARBLE_COUNT     : positive := 50_000_000;
        SIREN_LOW_COUNT  : positive := 83_333;
        SIREN_HIGH_COUNT : positive := 55_555;
        CHIME_COUNT      : positive := 50_000
    );
    port(
        clk      : in  std_logic;
        rst      : in  std_logic;
        sirenOn  : in  std_logic;
        chimeOn  : in  std_logic;
        audioOut : out std_logic
    );
end entity ToneGenerator;

architecture RTL of ToneGenerator is
    signal wave         :   std_logic := '0';
    signal toneCount    :   integer range 0 to SIREN_LOW_COUNT := 0;
    signal warble       :   std_logic := '0';
    signal warbleCount  :   integer range 0 to WARBLE_COUNT := 0;
    signal halfPeriod   :   integer range 0 to SIREN_LOW_COUNT := CHIME_COUNT;
begin
    warbler : process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                warbleCount <= 0;
                warble <= '0';
            elsif warbleCount = WARBLE_COUNT-1 then
                warbleCount <= 0;
                warble <= not warble;
            else
                warbleCount <= warbleCount + 1;
            end if;
        end if;
    end process warbler;

    selector : process (sirenOn, warble)
    begin
        if sirenOn = '1' and warble = '0' then
            halfPeriod <= SIREN_LOW_COUNT;
        elsif sirenOn = '1' then
            halfPeriod <= SIREN_HIGH_COUNT;
        else
            halfPeriod <= CHIME_COUNT;
        end if;
    end process selector;

    toner : process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                toneCount <= 0;
                wave <= '0';
            elsif sirenOn = '0' and chimeOn = '0' then
                toneCount <= 0;
                wave <= '0';
            elsif toneCount >= halfPeriod - 1 then
                toneCount <= 0;
                wave <= not wave;
            else
                toneCount <= toneCount + 1;
            end if;
        end if;
    end process toner;

    -- the Nexys audio output is open drain, we pull it low or let it float and the filter on the board
    -- does the rest, the siren swaps between two pitches every half second => the warble
    audioOut <= '0' when wave = '0' else 'Z';

end architecture RTL;