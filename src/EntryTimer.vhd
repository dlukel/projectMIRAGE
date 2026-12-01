library ieee;
use ieee.std_logic_1164.all;

entity EntryTimer is
    generic(
        CLOCK_RATE : positive := 100_000_000;
        DELAY      : positive := 15
    );
    port(
        clk    : in  std_logic;
        rst    : in  std_logic;
        enable : in  std_logic;
        done   : out std_logic
    );
end entity EntryTimer;

architecture RTL of EntryTimer is
    constant LIMIT : positive := CLOCK_RATE * DELAY;
    signal cnt : integer range 0 to LIMIT := 0;
begin
    timer : process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                cnt <= 0;
            elsif enable = '0' then
                cnt <= 0;

            -- once we reach the limit we park here and done stays high until enable drops,
            -- so the controller sees entryDelayDone as a level and cannot miss it
            elsif cnt = LIMIT then
                null;
            else
                cnt <= cnt + 1;
            end if;
        end if;
    end process timer;

    done <= '1' when cnt = LIMIT else '0';
end architecture RTL;
