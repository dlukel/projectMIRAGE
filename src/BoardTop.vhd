library ieee;
use ieee.std_logic_1164.all;

entity BoardTop is
    port (
        clk       : in  std_logic;
        cpuResetN : in  std_logic;
        sw        : in  std_logic_vector(15 downto 0);
        btnC      : in  std_logic;
        btnU      : in  std_logic;
        btnD      : in  std_logic;
        btnL      : in  std_logic;
        btnR      : in  std_logic;
        led       : out std_logic_vector(15 downto 0);
        seg       : out std_logic_vector(6 downto 0);
        an        : out std_logic_vector(7 downto 0);
        audPwm    : out std_logic;
        audSd     : out std_logic
    );
end entity BoardTop;

architecture Structural of BoardTop is
begin

end architecture Structural;
