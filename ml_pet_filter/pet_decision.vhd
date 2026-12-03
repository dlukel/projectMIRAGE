-- pet_decision.vhd
-- ML pet filter, decision stage: Model B (logistic regression) as integer maths.
--
-- In Python the model is:  human if  w1*(p2p-mean1)/scale1 + w2*(energy-mean2)/scale2 + b >= 0
-- Expanding the brackets and folding the scaler into the weights gives one line:
--     human if  0.07333*p2p - 0.0000137*energy - 5.0155 >= 0
-- Dividing everything by the energy weight (and using 125*energy, see below) gives whole numbers:
--     human if  667833*p2p - energy_x125 - 45678281 >= 0
-- This integer rule gives the same answer as Model B on all 2000 human/dog recordings.
--
-- energy_x125 = 125 * energy. It is a whole number, and the later feature block can make it
-- without dividing: 125*energy = 125*sum(x^2) - (sum(x))^2  (125 samples per recording).
-- Largest possible value for 8-bit samples is about 2.5e8, so 28 bits.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity pet_decision is
    port (
        p2p         : in  std_logic_vector(7 downto 0);   -- max - min of the recording (0..255)
        energy_x125 : in  std_logic_vector(27 downto 0);  -- 125 * energy (whole number)
        is_human    : out std_logic                       -- 1 = person, 0 = dog
    );
end pet_decision;

architecture dataflow of pet_decision is
    constant A : integer := 667833;      -- p2p weight
    constant C : integer := -45678281;   -- constant term

    signal p2p_term : signed(31 downto 0);
    signal score    : signed(31 downto 0);
begin
    -- A needs 21 bits signed, p2p becomes 9 bits signed (extra '0' so it stays positive)
    p2p_term <= resize(to_signed(A, 21) * signed('0' & p2p), 32);

    score <= p2p_term
             - signed(resize(unsigned(energy_x125), 32))
             + to_signed(C, 32);

    is_human <= '1' when score >= 0 else '0';
end dataflow;
