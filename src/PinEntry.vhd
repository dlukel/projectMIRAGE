library ieee;
use ieee.std_logic_1164.all;

entity PinEntry is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        digitIn    : in  std_logic_vector(3 downto 0);
        digitEnter : in  std_logic;
        clearEntry : in  std_logic;
        typedPin   : out std_logic_vector(15 downto 0);
        keyEnter   : out std_logic;
        digitCount : out integer range 0 to 4
    );
end entity PinEntry;

architecture RTL of PinEntry is
    signal pinReg   : std_logic_vector(15 downto 0) := (others => '0');
    signal countReg : integer range 0 to 4 := 0;
    signal fireReg  : std_logic := '0';
begin
    collect : process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                pinReg <= (others => '0');
                countReg <= 0;
                fireReg <= '0';
            elsif clearEntry = '1' then
                countReg <= 0;
                fireReg <= '0';

            -- the fourth digit shifts in and fires keyEnter for one clock, so every four digits are one attempt
            elsif digitEnter = '1' and countReg = 3 then
                pinReg <= pinReg(11 downto 0) & digitIn;
                countReg <= 0;
                fireReg <= '1';
            elsif digitEnter = '1' then
                pinReg <= pinReg(11 downto 0) & digitIn;
                countReg <= countReg + 1;
                fireReg <= '0';
            else
                fireReg <= '0';
            end if;
        end if;
    end process collect;
    typedPin <= pinReg;
    keyEnter <= fireReg;
    digitCount <= countReg;
end architecture RTL;
