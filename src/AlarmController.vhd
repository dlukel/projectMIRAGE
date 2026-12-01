library ieee;
use ieee.std_logic_1164.all;

entity AlarmController is
    port (
        clk            :   in  std_logic;
        rst            :   in  std_logic;
        armRequest     :   in  std_logic;
        pirMotion      :   in  std_logic;
        doorContact    :   in std_logic;
        windowContact  :   in std_logic;
        homeMode       :   in std_logic;
        entryDelayDone :   in  std_logic;
        pinAccepted    :   in  std_logic;
        pinRejected    :   in  std_logic;
        masterReset    :   in  std_logic;
        faultMask      :   in  std_logic_vector(6 downto 0);
        armedLamp      :   out std_logic;
        homeLamp       :   out std_logic;
        entryChime     :   out std_logic;
        sirenDrive     :   out std_logic;
        acceptTone     :   out std_logic;
        lockoutLamp    :   out std_logic;
        stateOut       :   out std_logic_vector(6 downto 0)
    );
end entity AlarmController;

architecture RTL of AlarmController is
    subtype stateCode is std_logic_vector(6 downto 0);
    constant IDLE      : stateCode := "0000000";
    constant ARMED_HOME : stateCode := "0001111";
    constant ARMED_AWAY : stateCode := "1100110";
    constant TRIGGERED : stateCode := "0110011";
    constant ALARM     : stateCode := "0111100";
    constant DISARMED  : stateCode := "1010101";
    constant LOCKOUT   : stateCode := "1011010";
    signal currentState : stateCode := IDLE;
    signal nextState    : stateCode;
    attribute fsm_encoding : string;
    attribute fsm_encoding of currentState : signal is "none";
    signal strikeCount  :   integer range 0 to 2;
    signal lockLatch    :   std_logic := '0';

    begin
        stateRegister : process (clk)
        begin
            if rising_edge(clk) then
                if rst = '1' then
                    currentState <= IDLE;
                else
                    currentState <= nextState xor faultMask;
                end if;
            end if;
        end process stateRegister;

        strikeCounter : process (clk)
        begin
            if rising_edge(clk) then
                if rst = '1' then
                    strikeCount <= 0;
                elsif currentState = IDLE or currentState = DISARMED then
                    strikeCount <= 0;
                elsif currentState = ALARM and pinRejected = '1' and strikeCount < 2 then
                    strikeCount <= strikeCount + 1;
                end if;
            end if;
        end process strikeCounter;

        lockMemory : process (clk)
        begin
            if rising_edge(clk) then
                if rst = '1' then
                    lockLatch <= '0';
                elsif currentState = LOCKOUT and masterReset = '1' then
                    lockLatch <= '0';
                elsif nextState = LOCKOUT then
                    lockLatch <= '1';
                end if;
            end if;
        end process lockMemory;

        nextStateLogic : process (currentState, armRequest, entryDelayDone, 
                                  pinAccepted, pinRejected, masterReset, strikeCount, 
                                  pirMotion, doorContact, windowContact, homeMode, lockLatch)
        begin
            nextState <= currentState;
            case currentState is
                when IDLE =>
                    if armRequest = '1' and homeMode = '1' then
                        nextState <= ARMED_HOME;
                    elsif armRequest = '1' then
                        nextState <= ARMED_AWAY;
                    end if;
                when ARMED_HOME =>
                    if doorContact = '1' or windowContact = '1' then
                        nextState <= TRIGGERED;
                    end if;
                when ARMED_AWAY =>
                    if doorContact = '1' or windowContact = '1' or pirMotion = '1' then
                        nextState <= TRIGGERED;
                    end if;
                when TRIGGERED =>
                    if pinAccepted = '1' then 
                        nextState <= DISARMED;
                    elsif entryDelayDone = '1' then
                        nextState <= ALARM;
                    end if;
                when ALARM =>
                    if pinAccepted = '1' then
                        nextState <= DISARMED;
                    elsif pinRejected = '1' and strikeCount = 2 then
                        nextState <= LOCKOUT;
                    end if;
                when LOCKOUT =>
                    if masterReset = '1' then
                        nextState <= IDLE;
                    end if;
                when DISARMED =>
                    nextState <= IDLE;
                when others =>
                    if lockLatch = '1' then
                        nextState <= LOCKOUT;
                    else
                        nextState <= ALARM;
                    end if;
            end case;
        end process nextStateLogic;

        outputLogic : process (currentState)
        begin
            armedLamp   <= '0';
            entryChime  <= '0';
            sirenDrive  <= '0';
            acceptTone  <= '0';
            lockoutLamp <= '0';
            homeLamp    <= '0';

            case currentState is
                when IDLE =>
                    null;
                when ARMED_HOME =>
                    armedLamp <= '1';
                    homeLamp <= '1';
                when ARMED_AWAY =>
                    armedLamp <= '1';
                when TRIGGERED =>
                    armedLamp <= '1';
                    entryChime <= '1';
                when DISARMED =>
                    acceptTone <= '1';
                when ALARM =>
                    armedLamp <= '1';
                    sirenDrive <= '1';
                when LOCKOUT =>
                    armedLamp <= '1';
                    sirenDrive <= '1';
                    lockoutLamp <= '1';
                when others =>
                    armedLamp <= '1';
                    sirenDrive <= '1';
            end case;
        end process outputLogic;
    stateOut <= currentState;

end architecture RTL;
