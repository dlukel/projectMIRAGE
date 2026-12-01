library ieee;
use ieee.std_logic_1164.all;

entity Synchronizer is
    port (
        clk     : in  std_logic;
        asyncIn : in  std_logic;
        syncOut : out std_logic
    );
end entity Synchronizer;

architecture RTL of Synchronizer is
    signal firstFF  :   std_logic := '0';
    signal secondFF :   std_logic := '0';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of firstFF, secondFF : signal is "TRUE";
begin
    synchronize : process (clk)
    begin
        if rising_edge(clk) then
            -- two flip flops in a row, the first one may go metastable when the switch changes
            -- right on the edge, but it has a whole clock to settle before the second one samples it
            firstFF <= asyncIn;
            secondFF <= firstFF;
        end if;
    end process synchronize;
    syncOut <= secondFF;
end architecture RTL;
