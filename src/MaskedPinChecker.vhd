library ieee;
use ieee.std_logic_1164.all;

entity MaskedPinChecker is
    generic (
        N_DIGITS   : positive := 4;
        STORED_PIN : std_logic_vector := B"0001_1001_0110_0111"
    );
    port (
        keyEnter    : in  std_logic;
        typedPin    : in  std_logic_vector(4*N_DIGITS - 1 downto 0);
        mask        : in  std_logic_vector(4*N_DIGITS - 1 downto 0);
        pinAccepted : out std_logic;
        pinRejected : out std_logic
    );
end entity MaskedPinChecker;

architecture RTL of MaskedPinChecker is
    constant PIN : std_logic_vector(4*N_DIGITS-1 downto 0) := STORED_PIN;
    signal mismatch     : std_logic;
    signal allEqual     : std_logic;
    signal maskedTyped  : std_logic_vector(4*N_DIGITS-1 downto 0);
    signal maskedStored : std_logic_vector(4*N_DIGITS-1 downto 0);
    attribute DONT_TOUCH : string;
    attribute DONT_TOUCH of mismatch, allEqual, maskedTyped, maskedStored : signal is "TRUE";
begin
    -- both PINs get XORed with the SAME fresh random word, (a xor m) = (b xor m) only when a = b
    -- so the answer stays the same while the values on the comparator wires keep changing
    -- and someone probing them does not see the real PIN
    maskedTyped  <= typedPin xor mask;
    maskedStored <= PIN xor mask;

    compareBits : process (maskedTyped, maskedStored)
        variable anyDiff : std_logic;
        variable everyEq : std_logic;
    begin
        anyDiff := '0';
        everyEq := '1';
        for g in maskedTyped'range loop
            anyDiff := anyDiff or  (maskedTyped(g) xor  maskedStored(g));
            everyEq := everyEq and (maskedTyped(g) xnor maskedStored(g));
        end loop;
        mismatch <= anyDiff;
        allEqual <= everyEq;
    end process compareBits;

    pinAccepted <= keyEnter and allEqual and (not mismatch);
    pinRejected <= keyEnter and not (allEqual and (not mismatch));
end architecture RTL;
