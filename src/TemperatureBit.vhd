library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

entity TemperatureBit is
    port (
        clk     : in  std_logic;
        tempBit : out std_logic
    );
end entity TemperatureBit;

architecture RTL of TemperatureBit is
    signal endOfConv : std_logic;
    signal channel   : std_logic_vector(4 downto 0);
    signal readEn    : std_logic := '0';
    signal dataReady : std_logic;
    signal dataOut   : std_logic_vector(15 downto 0);
    signal lastBit   : std_logic := '0';
begin
    sensor : XADC
        generic map (
            INIT_40 => X"0000",
            INIT_41 => X"0000",
            INIT_42 => X"0800"
        )
        port map (
            DCLK         => clk,
            RESET        => '0',
            DADDR        => "0000000",
            DEN          => readEn,
            DWE          => '0',
            DI           => (others => '0'),
            DO           => dataOut,
            DRDY         => dataReady,
            EOC          => endOfConv,
            CHANNEL      => channel,
            CONVST       => '0',
            CONVSTCLK    => '0',
            VP           => '0',
            VN           => '0',
            VAUXP        => (others => '0'),
            VAUXN        => (others => '0'),
            ALM          => open,
            OT           => open,
            BUSY         => open,
            EOS          => open,
            MUXADDR      => open,
            JTAGBUSY     => open,
            JTAGLOCKED   => open,
            JTAGMODIFIED => open
        );

    reader : process (clk)
    begin
        if rising_edge(clk) then
            if endOfConv = '1' and channel = "00000" then
                readEn <= '1';
            else
                readEn <= '0';
            end if;
            if dataReady = '1' then
                -- the 12 bit result sits in bits 15 downto 4, so bit 4 is its least significant bit
                -- which is mostly noise, and noise is what we want
                lastBit <= dataOut(4);
            end if;
        end if;
    end process reader;

    tempBit <= lastBit;
end architecture RTL;