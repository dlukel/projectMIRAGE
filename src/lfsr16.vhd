library ieee;
use ieee.std_logic_1164.all;

entity lfsr16 is 
    port (
        clk      :   in std_logic;
        rst      :   in std_logic;
        entropyIn   :   in std_logic;
        randomWord  :   out std_logic_vector(15 downto 0)
    );
end entity lfsr16;

architecture RTL of lfsr16 is
    signal shiftReg     :   std_logic_vector(15 downto 0);
    signal feedback     :   std_logic;

begin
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
