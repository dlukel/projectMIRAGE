library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity FaultInjector is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        attack     : in  std_logic;
        randomWord : in  std_logic_vector(15 downto 0);
        faultMask  : out std_logic_vector(6 downto 0)
    );
end entity FaultInjector;

architecture RTL of FaultInjector is
    signal posA : integer range 0 to 7;
    signal posB : integer range 0 to 7;
    signal posC : integer range 0 to 7;
    signal pickMask : std_logic_vector(6 downto 0);
begin
    posA <= to_integer(unsigned(randomWord(2 downto 0)));
    posB <= to_integer(unsigned(randomWord(5 downto 3)));
    posC <= to_integer(unsigned(randomWord(8 downto 6)));

    -- THREE random positions from 0 to 7 and position 7 does not exist, so the mask has 0 to 3 bits
    -- and never 4, the most our simplex code can always catch
    maskLoop : for g in 0 to 6 generate
        pickMask(g) <= '1' when posA = g or posB = g or posC = g else '0';
    end generate maskLoop;

    fire : process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                faultMask <= (others => '0');
            elsif attack = '1' then
                faultMask <= pickMask;
            else
                faultMask <= (others => '0');
            end if;
        end if;
    end process fire;
end architecture RTL;