library ieee;
use ieee.std_logic_1164.all;

entity synchronizerTwoFFs is 
    port (
        clk     :       in std_logic;
        asyncIn :       in std_logic;
        syncOut :       out std_logic
    );
end entity synchronizerTwoFFs;

architecture RTL of synchronizerTwoFFs is
    signal firstFF  :   std_logic := '0';
    signal secondFF :   std_logic := '0';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of firstFF, secondFF : signal is "TRUE"; 
begin
    synchronize : process (clk)
    begin
        if rising_edge(clk) then
            firstFF <= asyncIn;
            secondFF <= firstFF;
        end if;
    end process synchronize;
    syncOut <= secondFF;
end architecture RTL;
