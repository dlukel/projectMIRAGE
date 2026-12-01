library ieee;
use ieee.std_logic_1164.all;

entity RingOscillator is
    generic(
        STAGES : positive := 3
    );
    port (
        enable  : in  std_logic;
        ringOut : out std_logic
    );
end entity RingOscillator;

architecture RTL of RingOscillator is
    signal chain : std_logic_vector(STAGES - 1 downto 0) := (others => '0');
    attribute ALLOW_COMBINATORIAL_LOOPS : string;
    attribute ALLOW_COMBINATORIAL_LOOPS of chain : signal is "TRUE";
    attribute DONT_TOUCH : string;
    attribute DONT_TOUCH of chain : signal is "TRUE";
begin
    -- an odd number of inverters in a loop cannot settle so it keeps oscillating,
    -- its speed drifts with voltage and temperature and that jitter is our randomness
    -- the after 1 ns is only there so the simulator does not loop forever, synthesis ignores it
    chain(0) <= not (chain(STAGES - 1) and enable);
    stageLoop : for g in 1 to STAGES - 1 generate
        chain(g) <= not chain(g-1) after 1 ns;
    end generate stageLoop;
    ringOut <= chain(STAGES - 1);
end architecture RTL;