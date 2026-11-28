library ieee;
use ieee.std_logic_1164.all;

entity pinChecker is
    generic (
        N_DIGITS   : positive := 2;
        STORED_PIN : std_logic_vector := "01000111"
    );
    port (
        keyEnter    : in  std_logic;
        typedPin    : in  std_logic_vector(4*N_DIGITS-1 downto 0);
        pinAccepted : out std_logic;
        pinRejected : out std_logic
    );
end entity pinChecker;

architecture dataflow of pinChecker is
    constant PIN : std_logic_vector(4*N_DIGITS-1 downto 0) := STORED_PIN;
    signal mismatch : std_logic;
    signal allEqual : std_logic;
begin

    compareBits : process (typedPin)
        variable anyDiff : std_logic;
        variable everyEq : std_logic;
    begin
        anyDiff := '0';
        everyEq := '1';
        for g in typedPin'range loop
            anyDiff := anyDiff or  (typedPin(g) xor  PIN(g));
            everyEq := everyEq and (typedPin(g) xnor PIN(g));
        end loop;
        mismatch <= anyDiff;
        allEqual <= everyEq;
    end process compareBits;

    pinAccepted <= keyEnter and allEqual and (not mismatch);
    pinRejected <= keyEnter and not (allEqual and (not mismatch));

end architecture dataflow;
