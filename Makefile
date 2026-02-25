UNAME := $(shell uname)
include Makefile.header

LDFLAGS	+= -Ttext 0 -e startup_32
CFLAGS	+= $(RAMDISK) -Iinclude
CPP	+= -Iinclude

ARCHIVES=kernel/kernel.o
DRIVERS =kernel/chr_drv/chr_drv.a

.c.s:
	@$(CC) $(CFLAGS) -S -o $*.s $<
.s.o:
	@$(AS)  -o $*.o $<
.c.o:
	@$(CC) $(CFLAGS) -c -o $*.o $<

all: boot/bootsect boot/setup tools/system
	@cp -f tools/system system.tmp
	@$(STRIP) system.tmp
    # 移除.note(调试信息) .comment(注释信息) 从elf变为纯二进制
	@$(OBJCOPY) -O binary -R .note -R .comment system.tmp tools/kernel
	@tools/build.sh boot/bootsect boot/setup tools/kernel  what.img $(ROOT_DEV)
	@rm system.tmp
	@rm -f tools/kernel
	@sync

kernel/chr_drv/chr_drv.a:
	@make -C kernel/chr_drv
# 进入kernel文件夹，执行默认目标（第一个目标）
kernel/kernel.o:
	@make -C kernel

#-R .pdr  移除.pdr段（程序调试信息段）
#-R .comment 移除.comment段（编译器/链接器版本信息）
#-R .note 移除.note段（附加的ELF格式说明信息）
#-S 等同于--strip-all，移除所有符号信息和重定位信息
#-O binary 指定输出格式为原始二进制文件（没有任何ELF头或节区信息）
#boot/bootsect 输入文件（同时也是输出文件，原地转换）
boot/bootsect: boot/bootsect.s
	@$(AS) -o boot/bootsect.o boot/bootsect.s
	@$(LD) $(LDFLAGS) -o boot/bootsect boot/bootsect.o
	@$(OBJCOPY) -R .pdr -R .comment -R.note -S -O binary boot/bootsect

boot/setup: boot/setup.s
	@$(AS) -o boot/setup.o boot/setup.s
	@$(LD) $(LDFLAGS) -o boot/setup boot/setup.o
	@$(OBJCOPY) -R .pdr -R .comment -R.note -S -O binary boot/setup

boot/head.o: boot/head.s
	@$(AS) -o boot/head.o boot/head.s

tools/system: boot/head.o init/main.o $(ARCHIVES) \
    $(DRIVERS)
	@$(LD) $(LDFLAGS) boot/head.o init/main.o \
    $(ARCHIVES) $(DRIVERS) -o tools/system

run: what.img
	@qemu-system-i386 -boot a -fda what.img

clean:
	@rm -f what.img System.map tmp_make core boot/bootsect boot/setup
	@rm -f init/*.o tools/system boot/*.o typescript* info bochsout.txt
	@for i in mm fs kernel lib boot; do make clean -C $$i; done

init/main.o: init/main.c include/linux/head.h include/linux/tty.h \
include/stddef.h \
include/stdarg.h