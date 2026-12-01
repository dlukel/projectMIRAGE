library ieee;
use ieee.std_logic_1164.all;

entity SevenSegment is
    generic (
        REFRESH_COUNT : positive := 12_500
    );
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        stateCode  : in  std_logic_vector(6 downto 0);
        homeMode   : in  std_logic;
        digitCount : in  integer range 0 to 4;
        lockout    : in  std_logic;
        segments   : out std_logic_vector(6 downto 0);
        anodes     : out std_logic_vector(7 downto 0)
    );
end entity SevenSegment;

architecture RTL of SevenSegment is
    signal refreshCount : integer range 0 to REFRESH_COUNT := 0;
    signal digitSelect  : integer range 0 to 7 := 0;
    signal word         : string(1 to 4) := "    ";
    signal letter       : character := ' ';
    signal prompt       : string(1 to 4) := "    ";
    signal fullWord     : string(1 to 8) := "        ";
begin
    scanner : process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                refreshCount <= 0;
                digitSelect <= 0;
            elsif refreshCount = REFRESH_COUNT - 1 then
                refreshCount <= 0;
                if digitSelect = 7 then
                    digitSelect <= 0;
                else
                    digitSelect <= digitSelect + 1;
                end if;
            else
                refreshCount <= refreshCount + 1;
            end if;
        end if;
    end process scanner;

    wordPicker : process (stateCode)
    begin
        case stateCode is
            when "0000000" => word <= "IdLE";
            when "0001111" => word <= "Arnd";
            when "1100110" => word <= "Arnd";
            when "0110011" => word <= "trIG";
            when "0111100" => word <= "ALAr";
            when "1010101" => word <= "OPEn";
            when "1011010" => word <= "LOC ";

            -- any illegal code would show dashes, but it only lives for one clock before the decoder
            -- sends it to ALARM, so after an attack the display jumps straight to ALAr
            when others    => word <= "----";
        end case;
    end process wordPicker;

    letter <= fullWord(8 - digitSelect);

    letterDecoder : process (letter)
    begin
        case letter is
            when 'I'    => segments <= "1111001";
            when 'd'    => segments <= "0100001";
            when 'L'    => segments <= "1000111";
            when 'E'    => segments <= "0000110";
            when 'A'    => segments <= "0001000";
            when 'r'    => segments <= "0101111";
            when 'n'    => segments <= "0101011";
            when 'u'    => segments <= "1100011";
            when 't'    => segments <= "0000111";
            when 'G'    => segments <= "1000010";
            when 'O'    => segments <= "1000000";
            when 'P'    => segments <= "0001100";
            when 'C'    => segments <= "1000110";
            when '-'    => segments <= "0111111";
            when others => segments <= "1111111";
        end case;
    end process letterDecoder;

    promptPicker : process (lockout, digitCount, homeMode, stateCode)
    begin
        if lockout = '1' then
            prompt <= "CALL";
        elsif digitCount = 1 then
            prompt <= "P-  ";
        elsif digitCount = 2 then
            prompt <= "P-- ";
        elsif digitCount = 3 then
            prompt <= "P---";
        elsif stateCode = "0001111" then
            prompt <= "In  ";
        elsif stateCode = "1100110" then
            prompt <= "Out ";
        elsif homeMode = '1' then
            prompt <= "In  ";
        else
            prompt <= "Out ";
        end if;
    end process promptPicker;

    fullWord <= prompt & word;

    with digitSelect select
    anodes <= "11111110" when 0,
              "11111101" when 1,
              "11111011" when 2,
              "11110111" when 3,
              "11101111" when 4,
              "11011111" when 5,
              "10111111" when 6,
              "01111111" when 7,
              "11111111" when others;

end architecture RTL;