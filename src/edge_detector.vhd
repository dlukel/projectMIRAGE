library ieee;
use ieee.std_logic_1164.all;

entity edgeDetector is 
    port(
        clk         :   in std_logic;
        cleaned     :   in std_logic;
        edgeCleaned :   out std_logic
    );
end entity edgeDetector;

architecture RTL of edgeDetector is 
    signal cleanDelayed: std_logic := '0';
begin
    edgeDetect : process (clk)
    begin
        if rising_edge(clk) then
            cleanDelayed <= cleaned;
        end if;
    end process edgeDetect;
    edgeCleaned <= cleaned and not cleanDelayed;
end architecture RTL;

