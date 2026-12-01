library ieee;
use ieee.std_logic_1164.all;

entity EdgeDetector is
    port(
        clk         : in  std_logic;
        cleaned     : in  std_logic;
        edgeCleaned : out std_logic
    );
end entity EdgeDetector;

architecture RTL of EdgeDetector is
    signal cleanDelayed: std_logic := '0';
begin
    edgeDetect : process (clk)
    begin
        if rising_edge(clk) then
            cleanDelayed <= cleaned;
        end if;
    end process edgeDetect;

    -- high now and low one clock ago means a rising edge, so one press gives a pulse of one clock
    -- => a held button becomes the one clock strobe the controller expects
    edgeCleaned <= cleaned and not cleanDelayed;
end architecture RTL;

