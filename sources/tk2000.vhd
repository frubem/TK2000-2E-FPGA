-------------------------------------------------------------------------------
--
-- Top level of an Apple ][+
--
-- Stephen A. Edwards, sedwards@cs.columbia.edu
--
-------------------------------------------------------------------------------

-- phase 0	___|----|____|----|____|-----
-- phase 1	----|____|----|____|----|____
-- phase 2	____|----|____|----|____|----
-- Clock Q3	--|_|--|_|--|_|--|_|--|_|--|_
-- CPU R/W	
-- Address bus	---------X---------X---------
-- Data Capt	---O---------O---------O-----
-- CPU Dout	-------O-X-------O-X-------O-
-- IO & DevSel	---------X---------X---------


library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
-- use ieee.std_logic_unsigned.all;

entity tk2000 is
  port (
    -- clocks --
    CLK_14M        : in  std_logic;              -- 14.31818 MHz master clock
    CLK_2M         : out std_logic;
    PALMODE        : in std_logic;
    PHASE_ZERO     : buffer std_logic;
    PHASE_ONE      : buffer std_logic;
    PHASE_TWO      : buffer std_logic;
    FLASH_CLK      : in  std_logic;              -- approx. 2 Hz flashing char clock
    -- cpu -- 
    ADDR           : out unsigned(15 downto 0);  -- CPU address
    ram_addr       : out unsigned(17 downto 0);  -- RAM address
    saturn128k     : in  std_logic;
    D              : out unsigned(7 downto 0);   -- Data to RAM
    -- ram_do         : in unsigned(7 downto 0);    -- Data from RAM 
    ram_do         : in unsigned(15 downto 0);   -- Data from RAM (lo byte: MAIN RAM, hi byte: AUX RAM)
    aux            : buffer std_logic;           -- Write to MAIN or AUX RAM
    PD             : in unsigned(7 downto 0);    -- Data to CPU from peripherals
    CPU_WE         : out std_logic;              -- CPU write enable  
    ram_we         : out std_logic;              -- RAM write enable
    CPU_WAIT       : in std_logic;
    reset          : in  std_logic;
    IRQ_n          : in std_logic  := '1';
    NMI_n          : in std_logic  := '1';
    -- video ---   
    VIDEO          : out std_logic;
    HSYNC_N        : out std_logic;
    VSYNC_N        : out std_logic;
    COLOR_LINE     : out std_logic;
    COLOR_KILL     : out std_logic; 
    HBL            : buffer std_logic;
    VBL            : buffer std_logic;
    LD194          : out std_logic; 
    LDPS           : buffer std_logic;
    -- keyboard tk2000 --
    KBD_ROWS	   : out unsigned(7 downto 0) := (others => '0');
    KBD_COLS	   : in unsigned(5 downto 0) := (others => '0');
    KBD_CTRL	   : out std_logic;
    K              : in unsigned(7 downto 0);    -- Keyboard data
    -- cassete --
    TAPE_INPUT     : in  std_logic := '0';
    TAPE_OUTPUT    : out std_logic := '0';
    TAPE_MOTOR     : out std_logic_vector(1 downto 0) := (others => '0');	
    -- printer --
    LPT_STB        : out  std_logic := '0';
    LPT_BUSY	   : in   std_logic := '0';
    -- analog joystics --   
    -- GAMEPORT input bits:
    --  7    6    5    4    3   2   1    0
    -- pdl3 pdl2 pdl1 pdl0 pb3 pb2 pb1 casette
    GAMEPORT       : in std_logic_vector(7 downto 0);
    PDL_STROBE     : buffer std_logic;        -- Pulses high when C07x read
    -- apple2p / tk2000 -- i/o signals --
    IO_SELECT      : out std_logic_vector(7 downto 0);
    DEVICE_SELECT  : out std_logic_vector(7 downto 0);
    IO_STROBE      : out std_logic; 
    ROM_DISABLE    : in std_logic;
    -- speaker --
    speaker        : out std_logic;           -- One-bit speaker output
    -- debug --
    pcDebugOut     : out unsigned(15 downto 0);
    opcodeDebugOut : out unsigned(7 downto 0)
    );
end tk2000;

architecture rtl of tk2000 is

  component ramcard is
    port ( clk: in std_logic;
           reset_in: in std_logic;
           addr: in unsigned(15 downto 0);
           ram_addr: out unsigned(17 downto 0);          
           card_ram_we: out std_logic;
           card_ram_rd: out std_logic
    );
  end component;

  -- Clocks
  signal CLK_7M, VID7M  : std_logic;
  signal Q3, RAS_N, CAS_N, AX : std_logic;
  signal COLOR_REF : std_logic;
  signal CPU_EN : std_logic;

  -- From the timing generator
  signal VIDEO_ADDRESS : unsigned(15 downto 0);
  signal H_COUNT : std_logic_vector(6 downto 0);
  signal V_COUNT : std_logic_vector(8 downto 0);
  signal VA, VB, VC : std_logic;
  signal BLANK, LD194_I : std_logic;

  -- Soft switches rubemf
  signal softswitches_rubemf  : std_logic_vector(7 downto 0) := "00000000";
  signal softswitches_rubemf_status : std_logic_vector(7 downto 0);
  signal DISK_DISABLE         : std_logic; -- 0 - habilita (padrao) / 1 - desabilita interface de disco. nao existe no tk2000 original
  signal IOMAP                : std_logic; -- 0 - C000 -> C0FF (padrao) / 1 - C000 -> CFFF (extendido). nao existe no tk2000 original
  signal VIDEOMAP             : std_logic; -- muda a localizacao da pagina 2 de video para de A000h para 4000h (igual ao do apple 2p). nao existe no tk2000 original
  signal MAINAUX              : std_logic; -- alterna entre memoria principal e memoria auxiliar 0 - main, 1 - aux -- altzp no apple 2e
  signal DHGR                 : std_logic; -- alterna para dupla alta resoluca 0 - alta resolucao, 1 - dupla alta resolucao
  signal VIDEO_MAINAUX        : std_logic; -- 0 - paginas de video na memoria principal, 1 - paginas de video na memoria auxiliar
  signal RAMRD                : std_logic; -- RAMRD no apple2e
  signal RAMWR                : std_logic; -- RAMWRT no apple2e

  -- Soft switches tk2000
  signal softswitches_tk2000  : std_logic_vector(7 downto 0) := "00000000";
  signal softswitches_tk2000_status : std_logic_vector(7 downto 0);
  signal COLOR_MODE           : std_logic; -- TEXT_MODE no apple2e
  signal MOTOR_A              : std_logic; -- MIXED_MODE no apple2e
  signal PAGE2                : std_logic; -- igual ao apple2e
  signal MOTOR_B              : std_logic; -- HIRES_mode no apple2e
  -- signal LPT_STB              : std_logic; -- ANNUNCIATOR0 no apple2e
  signal ROMRAM_SELECT        : std_logic; -- ANNUNCIATOR1 no apple2e
  signal RESERVED_2           : std_logic; -- ANNUNCIATOR2 no apple2e  
  signal CONTROL              : std_logic; -- ANNUNCIATOR3 no apple2e

  -- CPU signals
  signal D_IN : unsigned(7 downto 0);
  signal D_OUT: unsigned(7 downto 0);
  signal A : unsigned(15 downto 0);
  signal we : std_logic;

  -- ROM signals
  signal rom_out : unsigned(7 downto 0);
  signal rom_addr : unsigned(13 downto 0);
  
  -- RAM signals 
  signal CPU_RAM_ADDR : unsigned(17 downto 0);
  signal DL : unsigned(7 downto 0);     -- Latched RAM data
  signal CPU_DL, VIDEO_DL : unsigned(7 downto 0);     -- Latched RAM data
  signal CPU_DL_LATCH, VIDEO_DL_LATCH : unsigned(15 downto 0);
  
  -- Bank Switched RAM signals
  signal C0xx : std_logic;
  signal Cxxx : std_logic;
  signal Dxxx : std_logic;
  signal HRAM_READ : std_logic;
  signal HRAM_PRE_WR : std_logic;
  signal HRAM_WR_N : std_logic;
  signal HRAM_BANK1 : std_logic;
 
  signal HRAM_READ_EN : std_logic;
  signal HRAM_WRITE_EN : std_logic;

  --- ramcard --- 
  signal card_addr : unsigned(17 downto 0);
  signal card_ram_rd : std_logic;
  signal card_ram_we : std_logic;
  signal ram_card_read : std_logic;
  signal ram_card_write : std_logic;
  signal ram_card_sel : std_logic;
  ---------------
  
  -- Address decoder signals
  signal RAM_SELECT : std_logic;
  signal HRAM_SELECT : std_logic;
  signal HRAM_CONTROL : std_logic;
  signal ROM_SELECT : std_logic;
  signal KEYBOARD_OUT : std_logic := '0';
  signal KEYBOARD_IN : std_logic := '0';
  signal TAPE_OUT : std_logic;
  signal SPEAKER_SELECT : std_logic;
  signal SOFTSWITCH_RUBEMF_SELECT : std_logic;
  signal SOFTSWITCH_TK2000_SELECT : std_logic;
  signal GAMEPORT_SELECT : std_logic;
   
  -- apple2p /tk2000 --
  signal ioselect  : std_logic_vector(7 downto 0);
  signal devselect : std_logic_vector(7 downto 0);

  -- Cassete signal
  signal TAPE_OUT_SIG : std_logic := '0';

  -- Speaker signal
  signal speaker_sig : std_logic := '0';         
  
 begin

  CLK_2M <= Q3;
 
  ram_addr <= CPU_RAM_ADDR when PHASE_ZERO = '1' else "00" & VIDEO_ADDRESS;
  -- ram_we <= we and RAM_SELECT when PHASE_ZERO = '1' else '0';
  ram_we <= (we and RAM_SELECT) or (we and HRAM_SELECT) or (we and ram_card_write) when PHASE_ZERO = '1' else '0';

  CPU_WE <= we;

  -- Latch RAM data on the rising edge of RAS
  
  -- CPU_DL <= ram_do(7 downto 0) when aux = '0' else ram_do(15 downto 8);

  -- RAM_data_latch : process (CLK_14M)
  -- begin
  --  if rising_edge(CLK_14M) then
  --    if AX = '1' and CAS_N = '0' and RAS_N = '0' and Q3 = '0' and if PHASE_ZERO = '0' then
        -- Latch video data at Phase 0
  --    end if;
  --  end if;
  -- end process;

  RAM_data_latch : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if AX = '0' and CAS_N = '0' and RAS_N = '0' and Q3 = '0' then
        if PHASE_ZERO = '0' then
          -- Latch video data at Phase 0
          VIDEO_DL_LATCH <= ram_do;
        else
          if aux = '0' then
           CPU_DL <= ram_do(7 downto 0); 
          else
           CPU_DL <= ram_do(15 downto 8);
          end if;
        end if;
      end if;
    end if;
  end process;

  VIDEO_DL <= VIDEO_DL_LATCH(7 downto 0) when PHASE_ZERO = '0' else VIDEO_DL_LATCH(15 downto 8);  

  ADDR <= A;
  D <= D_OUT;
  
  -- apple2p / tk2000 --  
  IO_SELECT <= ioselect;
  DEVICE_SELECT <= devselect;

  -- Address decoding

  rom_addr <= A(13 downto 0);

  address_decoder: process (A)
  begin
    ROM_SELECT <= '0';
    RAM_SELECT <= '0';
    HRAM_SELECT <= '0';
    HRAM_CONTROL <= '0';
    KEYBOARD_OUT <= '0';
    KEYBOARD_IN <= '0';
    TAPE_OUT <= '0';
    SPEAKER_SELECT <= '0';
    SOFTSWITCH_RUBEMF_SELECT <= '0';
    SOFTSWITCH_TK2000_SELECT <= '0';
    GAMEPORT_SELECT <= '0';
    PDL_STROBE <= '0';
    ioselect <= (others => '0');
    devselect <= (others => '0');
    IO_STROBE <= '0';
    case A(15 downto 14) is
      when "00" | "01" | "10" =>        -- 0000 - BFFF
        RAM_SELECT <= '1';
      when "11" => -- C000 - FFFF
        case A(13 downto 12) is
          when "00" =>                  -- C000 - CFFF
            case A(11 downto 8) is
              when x"0" =>              -- C000 - C0FF
                case A(7 downto 4) is
                  when x"0" =>          -- C000 - C00F
                    KEYBOARD_OUT <= '1';                
                  when x"1" =>          -- C010 - C01F
                    KEYBOARD_IN <= '1';
                  when x"2" =>          -- C020 - C02F
                    TAPE_OUT <= '1';
                  when x"3" =>          -- C030 - C03F
                    SPEAKER_SELECT <= '1';
                  when x"4" =>          -- C040 - C04F
                    SOFTSWITCH_RUBEMF_SELECT <= '1';
                  when x"5" =>          -- C050 - C05F
                    SOFTSWITCH_TK2000_SELECT <= '1';
                  when x"6" =>          -- C060 - C06F
                    GAMEPORT_SELECT <= '1';
                  when x"7" =>          -- C070 - C07F
                    PDL_STROBE <= '1';
                  when x"8" =>          -- C080 - C08F 
                    devselect(TO_INTEGER(A(6 downto 4))) <= '1';
                  when x"9" =>          -- C090 - C09F -- Null / Disk II (I/O) --
                    if DISK_DISABLE = '0' then
                      devselect(TO_INTEGER(A(6 downto 4))) <= '1';
                    end if;
                  when x"A" =>       -- C0A0 - C0AF
                    HRAM_CONTROL <= '1';
                  when x"B" | x"C" | -- C0B0 - C0FF -- Perifericos -- 
                       x"D" | x"E" | x"F" =>
		    devselect(TO_INTEGER(A(6 downto 4))) <= '1';
                  when others => null;                
                end case;
              when x"1" => -- C100 - C1FF -- Null / Disk II (Firmware) --
                if DISK_DISABLE = '0' then
                  ioselect(TO_INTEGER(A(10 downto 8))) <= '1';
                else 
                  if ROM_DISABLE = '0' then 
                    if ROMRAM_SELECT = '0' then 
                      ROM_SELECT <= '1';
                    else
                      HRAM_SELECT <= '1';
                    end if;
                  end if;
                end if;          
              when x"2" | x"3" | x"4" | -- C200 - C7FF --  ROM / RAM / Perifericos --
	           x"5" | x"6" | x"7" =>
                if IOMAP = '0' and ROM_DISABLE = '0' then 
                  if ROMRAM_SELECT = '0' then 
                    ROM_SELECT <= '1';
                  else
                    HRAM_SELECT <= '1';
                  end if;
                else
                  ioselect(TO_INTEGER(A(10 downto 8))) <= '1';
                end if;  
              when x"8" | x"9" | x"A" | x"B" |  -- C800 - CFFF  -- ROM / RAM / Perifericos --
                   x"C" | x"D" | x"E" | x"F" =>
                if IOMAP = '0' and ROM_DISABLE = '0' then 
                  if ROMRAM_SELECT = '0' then 
                    ROM_SELECT <= '1';
                  else
                    HRAM_SELECT <= '1';
                  end if;
                else
                    IO_STROBE <= '1';  
               end if;   
              when others => null;
            end case;
          when "01" =>    -- D000 - DFFF -- ROM / RAM --
            if ROM_DISABLE = '0' then 
              if ROMRAM_SELECT = '0' then
                ROM_SELECT <= '1';
                  else
                HRAM_SELECT <= '1';
              end if;
            end if;   
          when "10" | "11" =>    -- E000 - FFFF -- ROM / RAM --
            if ROM_DISABLE = '0' then 
              if ROMRAM_SELECT = '0' then
                ROM_SELECT <= '1';
                  else
                HRAM_SELECT <= '1';
              end if;
            end if;   
          when others => null;
        end case;
      when others => null;
    end case;        
  end process address_decoder;   
  
    aux_ctrl: process(A, we, RAMRD, RAMWR, VIDEO_MAINAUX, PAGE2, MAINAUX, ram_card_sel)
  begin
    aux <= '0';
    if ram_card_sel = '1' then
        aux <= '0';
    elsif A(15 downto 11) = "00000" or A(15 downto 14) = "11" then -- Page 00-07,C0-FF
        aux <= MAINAUX;
    elsif A(15 downto 13) = "001" then -- Page 20-3F
        aux <= (VIDEO_MAINAUX and (not PAGE2)) or (PAGE2 and ((RAMRD and not we) or (RAMWR and we)));
    elsif A(15 downto 13) = "010" then -- Page 40-5F
        aux <= (VIDEO_MAINAUX and (PAGE2 and VIDEOMAP)) or (not (PAGE2 and VIDEOMAP) and ((RAMRD and not we) or (RAMWR and we)));
    elsif A(15 downto 13) = "101" then -- Page A0-BF
        aux <= (VIDEO_MAINAUX and (PAGE2 and not VIDEOMAP)) or (not (PAGE2 and not VIDEOMAP) and ((RAMRD and not we) or (RAMWR and we)));
    else
        aux <= (RAMRD and not we) or (RAMWR and we);
    end if;
  end process aux_ctrl;

  speaker_ctrl: process (Q3)
  begin
    if rising_edge(Q3) then
      if PHASE_ZERO  = '1' and SPEAKER_SELECT = '1' then
        speaker_sig <= not speaker_sig;
      end if;
    end if;
  end process speaker_ctrl;

  speaker <= speaker_sig;

 cassete_ctrl: process (Q3)
   begin
    if rising_edge(Q3) then
      if PHASE_ZERO  = '1' and TAPE_OUT = '1' then
        TAPE_OUT_SIG <= not TAPE_OUT_SIG;
      end if;
    end if;
   end process cassete_ctrl;

   TAPE_OUTPUT <= TAPE_OUT_SIG;

 keyboard_ctrl: process (reset, Q3)
   begin
    if reset = '1' then
      KBD_ROWS <= (others => '0');
    elsif rising_edge(Q3) then
      if PHASE_ZERO = '1' and KEYBOARD_OUT = '1' and we = '1' then 
        KBD_ROWS <= D_OUT;
      end if;
	 end if; 	
   end process keyboard_ctrl; 

   softswitches_rubemf_ctrl: process (reset, Q3)
  begin
    if reset = '1' then
      softswitches_rubemf <= (others => '0');
    elsif rising_edge(Q3) then
      if PHASE_ZERO  = '1' and SOFTSWITCH_RUBEMF_SELECT = '1' then
        softswitches_rubemf(TO_INTEGER(A(3 downto 1))) <= A(0);
       end if;
    end if;
  end process softswitches_rubemf_ctrl;

  DISK_DISABLE   <= softswitches_rubemf(0);  -- C040/41 -- 0 - habilita / 1 - desabilita interface de disco. nao existe no tk2000 original
  IOMAP          <= softswitches_rubemf(1);  -- C042/43 -- 0 - C000 -> C0FF / 1 - C000 -> CFFF. nao existe no tk2000 original 
  VIDEOMAP       <= softswitches_rubemf(2);  -- C044/45 -- muda a localizacao da pagina 2 de video para de A000h para 4000h (igual ao do apple 2p). nao existe no tk2000 original
  MAINAUX        <= softswitches_rubemf(3);  -- C046/47 -- alterna entre memoria principal e memoria auxiliar 0 - main, 1 - aux -- altzp no apple 2e
  DHGR           <= softswitches_rubemf(4);  -- C048/49 -- alterna para dupla alta resoluca 0 - alta resolucao, 1 - dupla alta resolucao
  VIDEO_MAINAUX  <= softswitches_rubemf(5);  -- C04A/4B -- 0 - paginas de video na memoria principal, 1 - paginas de video na memoria auxiliar
  RAMRD          <= softswitches_rubemf(6);  -- C04C/4D -- RAMRD no apple2e
  RAMWR          <= softswitches_rubemf(7);  -- C04E/4F -- RAMWRT no apple2e

  softswitches_rubemf_status <= RAMWR &  RAMRD & VIDEO_MAINAUX & DHGR & MAINAUX & VIDEOMAP & IOMAP & DISK_DISABLE; 

  softswitches_tk2000_ctrl: process (reset, Q3)
  begin
    if reset = '1' then
      softswitches_tk2000 <= (others => '0');
    elsif rising_edge(Q3) then
      if PHASE_ZERO  = '1' and SOFTSWITCH_TK2000_SELECT = '1' then
        softswitches_tk2000(TO_INTEGER(A(3 downto 1))) <= A(0);
      end if;
    end if;
  end process softswitches_tk2000_ctrl;

  COLOR_MODE        <= softswitches_tk2000(0);    -- C050/51 -- TEXT_MODE no apple2e
  MOTOR_A           <= softswitches_tk2000(1);    -- C052/53 -- MIXED_MODE no apple2e
  PAGE2             <= softswitches_tk2000(2);    -- C054/55 -- igual no apple2e
  MOTOR_B           <= softswitches_tk2000(3);    -- C056/57 -- HIRES_mode no apple2e
  LPT_STB           <= softswitches_tk2000(4);    -- C058/59 -- ANNUNCIATOR0 no apple2e
  ROMRAM_SELECT     <= softswitches_tk2000(5);    -- C05A/5B -- ANNUNCIATOR1 no apple2e
  RESERVED_2        <= softswitches_tk2000(6);    -- C05C/5D -- ANNUNCIATOR2 no apple2e 
  CONTROL           <= softswitches_tk2000(7);    -- C05E/5F -- ANNUNCIATOR3 no apple2e 

  softswitches_tk2000_status <= CONTROL & VBL & ROMRAM_SELECT & "0" & "0" & PAGE2 & "0" & COLOR_MODE; 

  KBD_CTRL     <= CONTROL;
  -- COLOR_KILL   <= not COLOR_MODE;
  COLOR_LINE <= not COLOR_MODE;
  TAPE_MOTOR   <= MOTOR_A & MOTOR_B;

  hram_ctrl: process (CLK_14M, reset)
  begin
    if reset = '1' then
        HRAM_PRE_WR <= '0';
        HRAM_READ <= '0';
        HRAM_WR_N <= '0';
        HRAM_BANK1 <= '0';
    elsif rising_edge(CLK_14M) then
      if PHASE_ZERO = '1' and HRAM_CONTROL = '1' then
        HRAM_BANK1 <= A(3);
        HRAM_PRE_WR <= A(0) and not we;
        if (HRAM_PRE_WR and not we and A(0)) = '1' then
            HRAM_WR_N <= '0';
        elsif A(0) = '0' then
            HRAM_WR_N <= '1';
        end if;
        HRAM_READ <= not (A(0) xor A(1));
      end if;
    end if;
  end process hram_ctrl;

  C0xx <= '1' when A(15 downto 8) = x"C0" else '0';  
  Cxxx <= '1' when A(15 downto 12) = x"C" else '0';
  Dxxx <= '1' when A(15 downto 12) = x"D" else '0';
  HRAM_READ_EN <= HRAM_READ and ((A(15) and A(14) and (A(13) or A(12))) or ((Cxxx and not C0xx) and (not IOMAP))) ; -- IOMAP = 0, C1xx-Fxxx -- IOMAP = 1, Dxxx-Fxxx
  HRAM_WRITE_EN <= (not HRAM_WR_N) and ((A(15) and A(14) and (A(13) or A(12))) or ((Cxxx and not C0xx) and (not IOMAP))); -- IOMAP = 0, C1xx-Fxxx -- IOMAP = 1, Dxxx-Fxxx
  CPU_RAM_ADDR <= card_addr when ram_card_sel = '1' else "00" & A(15 downto 13) & (A(12) and ((not IOMAP) or (not (HRAM_BANK1 and Dxxx)))) & A(11 downto 0); -- IOMAP = 0, A12 = A12 -- IOMAP = 1, A12 se comporta como no language card do apple 2

  D_IN <= CPU_DL when RAM_SELECT = '1' or HRAM_SELECT = '1' or HRAM_READ_EN = '1' or ram_card_read = '1'          else   -- RAM
  -- D_IN <= DL when RAM_SELECT = '1' or HRAM_SELECT = '1' or HRAM_READ_EN = '1' or ram_card_read = '1'          else   -- RAM
          K when KEYBOARD_IN = '1'                                                                            else   -- Keyboard
          softswitches_rubemf_status(TO_INTEGER(A(2 downto 0))) & VIDEO_DL(6 downto 0) when (KEYBOARD_OUT = '1' and A(3) = '0' and we = '0')  else   -- softswitch rubemf 
          softswitches_tk2000_status(TO_INTEGER(A(2 downto 0))) & VIDEO_DL(6 downto 0) when (KEYBOARD_OUT = '1' and A(3) = '1' and we = '0')  else   -- softswitch tk2000
          GAMEPORT(TO_INTEGER(A(2 downto 0))) & VIDEO_DL(6 downto 0) when GAMEPORT_SELECT = '1'                              else   -- Gameport 
          rom_out when ROM_SELECT = '1'                                                                           else   -- ROMs
          VIDEO_DL_LATCH(7 downto 0) when TAPE_OUT = '1' or SPEAKER_SELECT = '1' or
                        SOFTSWITCH_RUBEMF_SELECT = '1' or SOFTSWITCH_TK2000_SELECT = '1' or 
                        PDL_STROBE = '1' or HRAM_CONTROL = '1'                                                    else   -- Floating bus
          PD;   
                                                                                                         -- Peripherals
  LD194 <= LD194_I;

  timing : entity work.timing_generator port map (
    CLK_14M        => CLK_14M,
    CLK_7M         => CLK_7M,
    VID7M          => VID7M,
    PALMODE        => PALMODE,
    CAS_N          => CAS_N,
    RAS_N          => RAS_N,
    Q3	           => Q3,
    AX             => AX,
    PHI0           => PHASE_ZERO,
    PHI1           => PHASE_ONE,
    PHI2           => PHASE_TWO,
    COLOR_REF      => COLOR_REF,
    PAGE2          => PAGE2,
    PAGE2_ADDR     => VIDEOMAP,
    DHGR            => DHGR,
    VIDEO_ADDRESS  => VIDEO_ADDRESS,
    H_COUNT	   => H_COUNT,
    V_COUNT	   => V_COUNT,
    VA             => VA,
    VB             => VB,
    VC             => VC,
    VBL            => VBL,
    HBL            => HBL,
    BLANK          => BLANK,
    LD194          => LD194_I,
    LDPS           => LDPS);

  video_display : entity work.video_generator port map (
    CLK_14M    => CLK_14M,
    CLK_7M     => CLK_7M,
    VID7M      => VID7M,
    DHGR        => DHGR, 
    AX         => AX,
    CAS_N      => CAS_N,
    H_COUNT    => H_COUNT,
    V_COUNT    => V_COUNT,
    VA         => VA,
    VB         => VB,
    VC         => VC,
    HBL        => HBL,                  
    VBL        => VBL,                  
    BLANK      => BLANK,
    -- DL         => VIDEO_DL_LATCH(7 downto 0),
    DL         => VIDEO_DL,
    LD194      => LD194_I,
    LDPS       => LDPS,
    VIDEO      => VIDEO,
    HSYNC_N    => HSYNC_N,
    VSYNC_N    => VSYNC_N);

  CPU_EN <= not PHASE_ZERO;
  
  cpu : entity work.cpu65xx
    generic map (
      pipelineOpcode => false,
      pipelineAluMux => false,
      pipelineAluOut => false)
    port map (
      clk            => Q3,
      -- enable         => CPU_EN,
      enable         => CPU_EN and not (CPU_WAIT),
      reset          => reset,
      nmi_n          => NMI_n,
      irq_n          => IRQ_n,
      di             => D_IN,
      do             => D_OUT,
      addr           => A,
      we             => we,
      debugPc        => pcDebugOut,
      debugOpcode    => opcodeDebugOut
    );

  -- Original Apple had asynchronous ROMs.  We use a synchronous ROM
  -- that needs its address earlier, hence the odd clock.
  
  roms : entity work.roms port map (
    address => std_logic_vector(rom_addr),
    clock  => CLK_14M,
    unsigned(q) => rom_out);

-----------------------------------------------------------------------  
  ram_card_d: component ramcard
    port map
    (
      clk => CLK_14M,
      reset_in => reset,
      addr => A,
      ram_addr => card_addr,
      card_ram_we => card_ram_we,
      card_ram_rd => card_ram_rd
    );
    
    ram_card_read  <= ROM_SELECT and saturn128k and card_ram_rd;
    ram_card_write <= ROM_SELECT and saturn128k and card_ram_we;
    ram_card_sel   <= ram_card_read or ram_card_write;

-----------------------------------------------------------------------
--
-- +-------------+-------------+ D000
-- |   BANCO A   |   BANCO B   |
-- |     4K      |     4K      |
-- |             |             |
-- +-------------+-------------+ E000
-- |                           |
-- |            8K             |
-- |                           |
-- +---------------------------+ FFFF
--
-- Pag. 122 manual tecnico
--
-- a expansao de memoria saturn 128k fica no slot 0 (C08X) no tk2000
-- e no slot 5 (C0DX) no apple 2 plus. por algum motivo desconhecido,
-- a saturn 128k so funcionou no slot 5 do tk2000. de qualquer forma,
-- eu nao conheco nehum programa que a utilize no tk2000.
-----------------------------------------------------------------------

end rtl;
	 

