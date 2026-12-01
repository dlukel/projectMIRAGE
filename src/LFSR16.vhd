library ieee;
use ieee.std_logic_1164.all;

entity LFSR16 is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        entropyIn  : in  std_logic;
        randomWord : out std_logic_vector(15 downto 0)
    );
end entity LFSR16;

architecture RTL of LFSR16 is
    signal shiftReg     :   std_logic_vector(15 downto 0);
    signal feedback     :   std_logic;

begin
    -- taps 16 14 13 11 give a maximal length LFSR, 65535 states before it repeats
    -- and on top we XOR in the entropy bit on each clock so the sequence does not repeat the same way
    feedback <= shiftReg(15) xor shiftReg(13) xor shiftReg(12)
                xor shiftReg(10) xor entropyIn;

    shifter : process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                shiftReg<= x"ACE1";
            else
                shiftReg <= shiftReg(14 downto 0) & feedback;
            end if;
        end if;
    end process shifter;

    randomWord <= shiftReg;
end architecture RTL;
