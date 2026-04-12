-------------------------------------------------------------------------------
--
-- Apple ][ Timing logic
--
-- Stephen A. Edwards, sedwards@cs.columbia.edu
--
-- Taken more-or-less verbatim from the schematics in the
-- Apple ][ reference manual
--
-- This takes a 14.31818 MHz master clock and divides it down to generate
-- the various lower-frequency signals (e.g., 7M, phase 0, colorburst)
-- as well as horizontal and vertical blanking and sync signals for the video
-- and the video addresses.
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

entity timing_generator is
  
  port (
    CLK_14M        : in  std_logic;           -- 14.31818 MHz master clock
    CLK_7M         : buffer std_logic := '0';
    VID7M          : out std_logic;
    PALMODE        : in  std_logic;
    Q3	           : buffer std_logic := '0'; -- 2 MHz signal in phase with PHI0
    RAS_N          : buffer std_logic := '0';
    CAS_N          : buffer std_logic := '0';
    AX             : buffer std_logic := '0';
    PHI0           : buffer std_logic := '0'; -- 1.0 MHz processor clock
    PHI1           : buffer std_logic := '0'; 
    PHI2           : buffer std_logic := '0'; 

    COLOR_REF      : buffer std_logic := '0'; -- 3.579545 MHz colorburst

    PAGE2          : in std_logic;
    PAGE2_ADDR     : in std_logic;
    DHGR            : in std_logic;

    VIDEO_ADDRESS  : out unsigned(15 downto 0);
    H_COUNT	   : out std_logic_vector(6 downto 0);
    V_COUNT	   : out std_logic_vector(8 downto 0);
    VA             : out std_logic;      
    VB             : out std_logic;
    VC             : out std_logic;
    HBL		   : buffer std_logic;      -- Horizontal blanking
    VBL		   : buffer std_logic;      -- Vertical blanking
    BLANK          : out std_logic;         -- Composite blanking
    LD194          : out std_logic;
    LDPS           : out std_logic
  );

end timing_generator;

architecture rtl of timing_generator is

  signal H : unsigned(6 downto 0) := "0000000";
  signal V : unsigned(8 downto 0) := "011111010";
  signal V_RESET: unsigned(8 downto 0);
  signal PHI0_S                   : std_logic   := '0';
  signal PHI2_S                   : std_logic   := '0';
  signal COLOR_DELAY_N            : std_logic;
  signal LDPS_MAIN, LDPS_AUX     : std_logic;
  
begin

  -- To generate the once-a-line hiccup: D1 pin 6
  COLOR_DELAY_N <=
    not (not COLOR_REF and (not AX and not CAS_N) and PHI0 and not H(6));

  -- The DRAM signal generator
  C2_74S195: process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if Q3 = '1' then -- shift
        (Q3, CAS_N, AX, RAS_N) <=
          unsigned'(CAS_N, AX, RAS_N, '0');
      else               -- load
        (Q3, CAS_N, AX, RAS_N) <=
          unsigned'(RAS_N, AX, COLOR_DELAY_N, AX);
      end if;
    end if;
  end process;

  -- The main clock signal generator
  B1_74S175 : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      COLOR_REF <= CLK_7M xor COLOR_REF;
      CLK_7M <= not CLK_7M;
      PHI2_S <= PHI0_S;
      if AX = '1' then
        PHI0_S <= not (Q3 xor PHI2_S);  -- B1 pin 10
      end if;
    end if;
  end process;

  PHI0       <=  PHI0_S;
  PHI1       <=  not PHI2_S;
  PHI2       <=  PHI2_S;

  VID7M      <=  (CLK_7M and not DHGR);

  LD194 <= (PHI0 and not AX and not CAS_N and not CLK_7M);
  LDPS_MAIN  <= (not PHI0 and AX and not CAS_N and not CLK_7M);
  LDPS_AUX <= (PHI0 and AX and not CAS_N and CLK_7M);
  LDPS <= LDPS_MAIN or (LDPS_AUX and DHGR);
  
  -- Horizontal and vertical counters
  V_RESET <= "011111010" when PALMODE = '0' else "011001000";

  -- Four four-bit presettable binary counters
  -- Seven-bit horizontal counter counts 0, 40, 41, ..., 7F (65 states)
  -- Nine-bit vertical counter counts $FA .. $1FF  (262 states)
  D11D12D13D14_74LS161 : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      -- True the cycle before the rising edge of LDPS_N: emulates
      -- the effects of using LDPS_N as the clock for the video counters
      if (PHI0 and not AX and ((Q3 and RAS_N) or
                              (not Q3 and COLOR_DELAY_N))) = '1' then
        if H(6) = '0' then H <= "1000000";
        else
          H <= H + 1;
          if H = "1111111" then
            V <= V + 1;
            if V = "111111111" then V <= V_RESET; end if;
          end if;
        end if;
      end if;
    end if;
    
  end process;
 
  H_COUNT <= std_logic_vector(H);
  V_COUNT <= std_logic_vector(V);
  VA <= V(0);
  VB <= V(1);
  VC <= V(2);

  HBL <= not (H(5) or (H(3) and H(4)));
  VBL <= V(6) and V(7);

  BLANK <= HBL or VBL;

  -- V_SYNC <= VBL and V(5) and not V(4) and not V(3) and
  --           not V(2) and (H(4) or H(3) or H(5));
  -- H_SYNC <= HBL and H(3) and not H(2);

  -- SYNC <= not (V_SYNC or H_SYNC);
  -- COLOR_BURST <= HBL and H(2) and H(3) and (COLOR_REF or TEXT_MODE);

  -- Video address calculation common --
  VIDEO_ADDRESS(2 downto 0) <= H(2 downto 0);
  VIDEO_ADDRESS(6 downto 3) <= (not H(5) &     V(6) & H(4) & H(3)) +
                               (    V(7) & not H(5) & V(7) &  '1') +
                               (                     "000" & V(6));
  VIDEO_ADDRESS(9 downto 7) <= V(5 downto 3);

  -- Video address calculation apple2p - page 1:2000, page 2:4000 --
  -- VIDEO_ADDRESS(14 downto 10) <=
  --   ("00" & HBL & PAGE2 & not PAGE2) when HIRES = '0' else
  --   (PAGE2 & not PAGE2 &  V(2 downto 0)); 
  -- VIDEO_ADDRESS(15) <= '0'; 

  -- Video address calculation mpf-ii / tk2000 - page 1:2000, page 2:A000 --
  -- VIDEO_ADDRESS(12 downto 10) <= V(2 downto 0);
  -- VIDEO_ADDRESS(14 downto 13) <= "01";
  -- VIDEO_ADDRESS(15) <= PAGE2; 
  
  video_page2_addr: process (CLK_14M)
  begin
   if rising_edge(CLK_14M) then
     -- Video address calculation mpf-ii / tk2000 - page 1:2000, page 2:A000 --
     if PAGE2_ADDR = '0' then 
       VIDEO_ADDRESS(12 downto 10) <= V(2 downto 0);
       VIDEO_ADDRESS(14 downto 13) <= "01";
       VIDEO_ADDRESS(15) <= PAGE2; 
     end if;
     -- Video address calculation apple2p - page 1:2000, page 2:4000 --
     if PAGE2_ADDR = '1' then
       VIDEO_ADDRESS(14 downto 10) <= PAGE2 & not PAGE2 &  V(2 downto 0); 
       VIDEO_ADDRESS(15) <= '0';
     end if;
   end if;  
   end process;
  
end rtl;
