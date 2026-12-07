
# TK-2000-2e
This is a bizarre experiment to make a CORE FOR THE MIST FPGA of the TK-2000 / MPF-II
with the double high resolution of the Apple 2e.  



This core is not original is based on: 

* https://ws0.org/tag/apple2/  (mist fpga),
* https://github.com/gyurco/apple2efpga (mist fpga),
* https://gitlab.com/victor.trucco/Multicore/-/tree/master/Computers/TK2000 (multicore 2
 fpga)

## Thanks to original developers

In the folder fpga-sources we have the vhdl/system verilog model
in the folder fpga-binaries we have the synthetized cores


## Features:
- disk loading via osd 
- tape input from the UART RX pin
- scanlines
- color, amber, green and black&white monitor
- we can select between  TK-2000 / MPF-II and Apple 2 Plus color palletes. the mpf-ii color pallete needed to be corrected but I don't know the values for that 
- there are some differences in TK-2000 and MPF-II ROMS. for me TK-2000 rom is better. I sinthetized 2 core versions one with TK-2000 ROM other with MPF-II ROM
- Apple 2 Plus joystick support (not present in original TK-2000 or MPF-II)
- Language Card in slot 2. The control
is the same. Now we can control the memory between C100 - FFFF in two ways:
by the traditional TK-2000 method and by the Apple 2p/2e method. However, for a reason
that I can't explain, if I synthesize the language card in slot 0 of the Apple 2p/2e, it
doesn't work. I believe there is something in the TK-2000 ROM that accesses this area.
- Saturn Card in slot 3.  Again, for a reason
that I can't explain, if I synthesize the Saturn card in slot 0 of the Apple 2p/2e, it
doesn't work. I believe there is something in the TK-2000 ROM that accesses this area.
- It is possible to disable part of the ROM to free up space for I/O, that is to restore the slot structure that exists in the Apple 2p and 2e
- Double High Resolution Graphics
- Now we can read the status of soft switches

## Soft switches

### TK-2000

These are the original soft switches of TK-2000 / MPF-II:

COLOR_MODE      -- C050/51 -- TEXT_MODE in Apple 2 Plus  

MOTOR_A         -- C052/53 -- MIXED_MODE in Apple 2 Plus

PAGE_SELECT     -- C054/55 -- Same in Apple 2 Plus

MOTOR_B         -- C056/57 -- HIRES_mode in Apple 2 Plus

LPT_STB         -- C058/59 -- ANNUNCIATOR0 in Apple 2 Plus

ROMRAM_SELECT   -- C05A/5B -- ANNUNCIATOR1 in Apple 2 Plus

RESERVED_4      -- C05C/5D -- ANNUNCIATOR2 in Apple 2 Plus

CONTROL         -- C05E/5F -- ANNUNCIATOR3 in Apple 2 Plus 

### TK-2000-2E

These softswitches didn't exist in original TK-2000 / MPF-II

DISK_DISABLE    -- C040/41 -- 0 - Enables / 1 - Disables disk interface. Does not exist in the original TK-2000 / MPF-II  

IO_RANGE        -- C042/43 -- 0 - C000 -> C0FF / 1 - C000 -> CFFF. Does not exist in the original TK-2000 / MPF-II  

VIDEOMAP        -- C044/45 -- Changes the location of video page 1 from 2000h to 8000h. This does not exist in the original TK-2000 / MPF-II.  

MAINAUX         -- C046/47  -- switches between main memory and auxiliary memory 0 - main, 1 - aux -- altzp on apple 2e 
 
DHGR            -- C048/49  -- switches to dual high resolution 0 - high resolution, 1 - dual high resolution

VIDEOM_MAINAUX  -- C04A/4B  -- 0 - video pages in main memory, 1 - video pages in auxiliary memory

RAMRD           -- C04C/4D  -- RAMRD in apple 2e

RAMWR           -- C04E/4F  -- RAMWRT in apple 2e

## Soft switches staus 

### TK-2000

  COLOR_MODE     -- C008  

  RESERVED       -- C009  

  PAGE2          -- C00A  

  RESERVED       -- C00B  

  RESERVED       -- C00C  

  ROMRAM_SELECT  -- C00D  

  VBL            -- C00E -- vertical blank  

  CONTROL        -- C00F

### TK-2000-2E

  DISK_DISABLE   -- C000  

  IOMAP          -- C001  

  VIDEOMAP       -- C002  

  MAINAUX        -- C003  

  DHGR           -- C004  

  VIDEO_MAINAUX  -- C005  

  RAMRD          -- C006  
   
  RAMWR          -- C007 

## MIST

section of mist.ini to map the keyboard to joystick. it has nothing to do with Apple 2 Plus joystick

```
[TK2000] 
joy_key_map=2,50      ; left
joy_key_map=1,4f      ; right 
joy_key_map=4,51      ; down
joy_key_map=8,52      ; up
joy_key_map=10,37     ; > - fire a
joy_key_map=20,2c     ; spc - fire b

[MPF-II] 
joy_key_map=2,50      ; left
joy_key_map=1,4f      ; right 
joy_key_map=4,51      ; down
joy_key_map=8,52      ; up
joy_key_map=10,37     ; > - fire a
joy_key_map=20,2c     ; spc - fire b
```

### DHGR Demonstration

There is a Demo disk at \software\dos\mpf2vga.nib


