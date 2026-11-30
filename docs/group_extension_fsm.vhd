library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all; -- for k=2

entity group_extension_fsm is
    port (clk,rst,arm,mode,door,window,motion,done,mrst: in std_logic;
        armed,warn,siren,locked,ack : out std_logic);
end group_extension_fsm;

architecture behavioural of group_extension_fsm is 
    type state is (IDLE,ARMED_HOME,ARMED_AWAY,TRIGGERED,ALARM,LOCKOUT,DISARMED);
    signal current_state: state := IDLE;
    signal next_state : state;
    signal k : unsigned (1 downto 0) := (others => '0');
    signal ok: std_logic; -- temporary , dependent after Loukas's PIN after merge
    signal bad: std_logic;

begin
    clock: process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                current_state <= IDLE;
            else
                current_state <= next_state;
            end if;
        end if; 
    end process;

    nxt: process(current_state,arm,mode,door,window,motion,bad,done,ok,k,mrst)
    begin
        next_state <= current_state;
        case current_state is 
            when IDLE =>
                    if (arm and not(mode)) = '1' then next_state <= ARMED_HOME; end if;
                    if (arm and mode) = '1' then next_state <= ARMED_AWAY; end if;
            when ARMED_HOME =>
                    if (door or window) = '1' then next_state <= TRIGGERED; end if;
            when ARMED_AWAY =>
                    if (door or window or motion) = '1' then next_state <= TRIGGERED; end if;
            when TRIGGERED =>
                    if (done) = '1' then next_state <= ALARM; end if;
            when ALARM =>
                    if ok = '1' then next_state <= DISARMED;
                    elsif bad = '1' and k= 2 then next_state <= LOCKOUT;
                    end if;
            when LOCKOUT =>
                    if (mrst) = '1' then next_state <= IDLE;end if;
            when DISARMED =>
                next_state <= IDLE;
        end case;
    end process nxt;

    counter : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' or current_state /= ALARM then k <= (others => '0');
            elsif bad = '1' and k<2 then k<= k+1;
            end if;
        end if;
    end process counter;

    armed <= '1' when current_state = ARMED_HOME 
    OR current_state = ARMED_AWAY 
    OR current_state =  TRIGGERED 
    OR  current_state = ALARM
    OR current_state = LOCKOUT
    else '0';

    warn <= '1' when current_state = TRIGGERED else '0';

    siren <= '1' when current_state = ALARM or current_state = LOCKOUT else '0';

    locked <= '1' when current_state = LOCKOUT else '0';

    ack <= '1' when current_state = DISARMED else '0';

end behavioural;