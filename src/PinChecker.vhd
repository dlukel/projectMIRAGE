-- Here we have the PinChecker that compares the
-- typed PIN with the stored PIN.
-- Pure combinational logic without a clock and without memory elements.
-- The controller only ever sees 2 answers, accepted or rejected
-- based on the correctness of the typed PIN against the stored
-- PIN.

library ieee;
use ieee.std_logic_1164.all;

entity PinChecker is
    generic (
        -- Number of digits, 2 for the individual version BUT
        -- 4 for our group version
        N_DIGITS   : positive := 2;

        -- The correct PIN in binary coded decimal (BCD),
        -- 4 bits per digit.
        -- Our AlarmSystem sets it to 1967
        STORED_PIN : std_logic_vector := "01000111"
    );
    port (
        -- One clock pulse when the user submits the PIN
        keyEnter    : in  std_logic;
        typedPin    : in  std_logic_vector(4*N_DIGITS-1 downto 0);
        pinAccepted : out std_logic;
        pinRejected : out std_logic
    );
end entity PinChecker;

architecture Dataflow of PinChecker is
    -- The copy of the stored PIN with the exact width of typedPin
    constant PIN : std_logic_vector(4*N_DIGITS-1 downto 0) := STORED_PIN;
    signal mismatch : std_logic;
    signal allEqual : std_logic;

    -- here we stop Vivado from merging the two compare paths into one,
    -- so a single stuck wire inside one path cannot open the system by itself
    attribute DONT_TOUCH : string;
    attribute DONT_TOUCH of mismatch, allEqual : signal is "TRUE";
begin
    -- The PIN is compared twice, in two different ways, for extra
    -- protection.
    -- Path 1 (anyDiff) ORs the XOR of every bit, it goes to 1
    -- if any bit differs.
    -- Path 2 (everyEq) ANDs the XNOR of every bit, it stays 1
    -- only if all bits match.
    compareBits : process (typedPin)
        variable anyDiff : std_logic;
        variable everyEq : std_logic;
    begin
        anyDiff := '0';
        everyEq := '1';

        -- We loop over every bit of the PIN and g is the bit index
        for g in typedPin'range loop
            anyDiff := anyDiff or  (typedPin(g) xor  PIN(g));
            everyEq := everyEq and (typedPin(g) xnor PIN(g));
        end loop;
        mismatch <= anyDiff;
        allEqual <= everyEq;
    end process compareBits;

    -- Accepted only when Enter is pressed and both paths agree
    -- that the PIN matches.
    pinAccepted <= keyEnter and allEqual and (not mismatch);

    -- Rejected whenever Enter is pressed and the PIN is not confirmed
    -- by both paths, so a normal wrong PIN and a disagreement between
    -- the two paths both count as a wrong PIN, which is the fail secure choice.
    pinRejected <= keyEnter and not (allEqual and (not mismatch));

end architecture Dataflow;
