-- tb_pet_decision.vhd
-- Feeds 6 real recordings from the TI test set (features computed in Python)
-- and checks that the hardware gives the same answer as Model B in Python.
-- Row 3 and row 6 are recordings Model B gets wrong, so the hardware must copy those mistakes too.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_pet_decision is end entity tb_pet_decision;   -- no ports

architecture sim of tb_pet_decision is
    signal p2p         : std_logic_vector(7 downto 0)  := (others => '0');
    signal energy_x125 : std_logic_vector(27 downto 0) := (others => '0');
    signal is_human    : std_logic;
begin
    uut : entity work.pet_decision
        port map (p2p => p2p, energy_x125 => energy_x125, is_human => is_human);

    check : process
    begin
        -- 1. Human_Motion_169: real person, Model B says person
        p2p <= std_logic_vector(to_unsigned(149, 8));
        energy_x125 <= std_logic_vector(to_unsigned(29549704, 28));
        wait for 10 ns;
        assert is_human = '1' report "row 1 (Human_169) should be 1" severity error;

        -- 2. Human_Motion_97: real person, Model B says person
        p2p <= std_logic_vector(to_unsigned(232, 8));
        energy_x125 <= std_logic_vector(to_unsigned(36924154, 28));
        wait for 10 ns;
        assert is_human = '1' report "row 2 (Human_97) should be 1" severity error;

        -- 3. Human_Motion_925: real person, Model B misses it (says dog)
        p2p <= std_logic_vector(to_unsigned(61, 8));
        energy_x125 <= std_logic_vector(to_unsigned(4610536, 28));
        wait for 10 ns;
        assert is_human = '0' report "row 3 (Human_925) should be 0" severity error;

        -- 4. Dog_Motion_779: dog, Model B says dog
        p2p <= std_logic_vector(to_unsigned(36, 8));
        energy_x125 <= std_logic_vector(to_unsigned(1396574, 28));
        wait for 10 ns;
        assert is_human = '0' report "row 4 (Dog_779) should be 0" severity error;

        -- 5. Dog_Motion_843: dog, Model B says dog
        p2p <= std_logic_vector(to_unsigned(12, 8));
        energy_x125 <= std_logic_vector(to_unsigned(160350, 28));
        wait for 10 ns;
        assert is_human = '0' report "row 5 (Dog_843) should be 0" severity error;

        -- 6. Dog_Motion_797: dog, Model B false alarm (says person)
        p2p <= std_logic_vector(to_unsigned(99, 8));
        energy_x125 <= std_logic_vector(to_unsigned(12282254, 28));
        wait for 10 ns;
        assert is_human = '1' report "row 6 (Dog_797) should be 1" severity error;

        report "TEST DONE: all 6 rows checked";
        wait;
    end process check;
end architecture sim;
