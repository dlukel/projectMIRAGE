library ieee;
use ieee.std_logic_1164.all;

entity Debouncer is
    generic (
        DB : positive := 1_000_000
    );
    port(
        clk   : in  std_logic;
        rst   : in  std_logic;
        noisy : in  std_logic;
        clean : out std_logic
    );
end entity Debouncer;

architecture RTL of Debouncer is
    signal stableLevel  :   std_logic := '0';
    signal stableCount  :   integer range 0 to (DB - 1) := 0;
begin

    debounce : process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                stableLevel <= '0';
                stableCount <= 0;

            -- ANY bounce back to the old level restarts the count
            -- so the output only moves after the button held the new level for DB clocks, 10 ms at 100 MHz
            elsif noisy = stableLevel then
                stableCount <= 0;
            elsif stableCount = DB - 1 then
                stableLevel <= noisy;
                stableCount <= 0;
            else
                stableCount <= stableCount + 1;
            end if;
        end if;
    end process debounce;

    clean <= stableLevel;

end architecture RTL;
