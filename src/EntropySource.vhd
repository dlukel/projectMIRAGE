library ieee;
use ieee.std_logic_1164.all;

entity EntropySource is
    port (
        clk        : in  std_logic;
        enable     : in  std_logic;
        tempBit    : in  std_logic;
        entropyBit : out std_logic
    );
end entity EntropySource;

architecture RTL of EntropySource is
    signal ring3    :   std_logic := '0';
    signal ring5    :   std_logic := '0';
    signal ring7    :   std_logic := '0';
    signal sync3    :   std_logic := '0';
    signal sync5    :   std_logic := '0';
    signal sync7    :   std_logic := '0';
begin
    ringA : entity work.RingOscillator
        generic map (STAGES => 3)
        port map (
            enable  => enable,
            ringOut => ring3
        );

    ringB : entity work.RingOscillator
        generic map (STAGES => 5)
        port map (
            enable  => enable,
            ringOut => ring5
        );

    ringC : entity work.RingOscillator
        generic map (STAGES => 7)
        port map (
            enable  => enable,
            ringOut => ring7
        );

    syncA : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => ring3,
            syncOut => sync3
        );

    syncB : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => ring5,
            syncOut => sync5
        );

    syncC : entity work.Synchronizer
        port map (
            clk     => clk,
            asyncIn => ring7,
            syncOut => sync7
        );

    -- three rings of 3 5 and 7 stages run at different speeds, so XORing them mixes three
    -- independent jitters, plus the noisy last bit of the temperature sensor
    entropyBit <= sync3 xor sync5 xor sync7 xor tempBit;

end architecture RTL;
