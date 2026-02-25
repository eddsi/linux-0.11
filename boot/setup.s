.code16
.equ INITSEG, 0x9000	# we move boot here - out of the way
.equ SYSSEG, 0x1000	# system loaded at 0x10000 (65536).
.equ SETUPSEG, 0x9020	# this is the current segment

.global _start, begtext, begdata, begbss, endtext, enddata, endbss
.text
begtext:
.data
begdata:
.bss
begbss:
.text

	ljmp $SETUPSEG, $_start
_start:
	mov %cs,%ax
	mov %ax,%ds
	mov %ax,%es
	mov $0x03, %ah
	xor %bh, %bh
	int $0x10

	mov $29, %cx
	mov $0x000b,%bx
	mov $msg2,%bp
	mov $0x1301, %ax
	int $0x10

	mov	$INITSEG, %ax
	mov	%ax, %ds
	mov	$0x03, %ah
	xor	%bh, %bh
	int	$0x10
	mov	%dx, %ds:0

	mov	$0x88, %ah          # ah = 0x88 这是 BIOS 中断 0x15 的功能号 0x88
	int	$0x15               # 获取1MB以上的扩展内存大小，返回值放在AX中
	mov	%ax, %ds:2          # 将返回值（以KB为单位）存储到内存地址 ds:2处

# Get video-card data:

	mov	$0x0f, %ah
	int	$0x10
	mov	%bx, %ds:4	# bh = display page
	mov	%ax, %ds:6	# al = video mode, ah = window width

# check for EGA/VGA and some config parameters

	mov	$0x12, %ah
	mov	$0x10, %bl
	int	$0x10
	mov	%ax, %ds:8
	mov	%bx, %ds:10
	mov	%cx, %ds:12

# Get hd0 data

	mov	$0x0000, %ax
	mov	%ax, %ds            # 数据段寄存器 ds=0 这意味着访问 物理地址 0x00000
	lds	%ds:4*0x41, %si     # 4 * 0x41= 0x104（十进制 260） ds:0x104：这是中断向量表中 INT 0x41 的中断处理程序地址
	                        # 从[0x0000:0x0104]读取4字节 低2字节(偏移)→ si 高2字节(段)→ ds 现在ds:si指向硬盘0的参数表
    mov	$INITSEG, %ax
	mov	%ax, %es            # es = 0x9000
	mov	$0x0080, %di        # 偏移地址 di = 0x0080 完整目标地址是 es:di = 0x9000:0x0080（物理地址 0x90080）
	mov	$0x10, %cx          # cx = 0x10（十进制 16）→ 要复制的字数
	rep                     # 重复执行后面的指令，直到 cx = 0
	movsb                   # 从 ds:si复制一个字节到 es:di
# 这段代码通常在读取内核前执行,将数据复制到 0x9000:0x0080（引导程序的工作区0x90000-0x90200）
# 目的是保存硬盘的物理参数（柱面、磁头、扇区数）
# 这样即使切换到保护模式后，内核也能知道硬盘的几何结构
# Get hd1 data

	mov	$0x0000, %ax
	mov	%ax, %ds
	lds	%ds:4*0x46, %si
	mov	$INITSEG, %ax
	mov	%ax, %es
	mov	$0x0090, %di
	mov	$0x10, %cx
	rep
	movsb

	mov $INITSEG,%ax
	mov %ax,%ds             # ds = 0x9000
	mov $SETUPSEG,%ax
	mov %ax,%es             # es = 0x9020

	mov $0x03, %ah          # ah = 0x03→ BIOS 视频中断功能 0x03：读取光标位置
	xor %bh,%bh
	int $0x10               # dh= 光标所在行（0 开始） dl= 光标所在列（0 开始） ch= 光标起始扫描线 cl= 光标结束扫描线
	mov $11,%cx             # cx = 11→ 要显示的字符数（字符串长度为 11 个字符）
	mov $0x000c,%bx
	mov $cur,%bp
	mov $0x1301,%ax
	int $0x10

##show detail
    mov %ds:0 ,%ax       # 1. 从 ds:0 读取16位数据放到ax
    call print_hex       # 2. 调用十六进制打印函数
    call print_nl

	mov	$0x01500, %ax       # 高字节 ah = 0x15：获取磁盘类型功能
	mov	$0x81, %dl
	int	$0x13               # 调用 BIOS 磁盘服务中断，执行功能 0x15 获取磁盘类型
	jc	no_disk1            # 如果调用失败(进位标志 CF=1) 跳转到 no_disk1错误处理
	cmp	$3, %ah             # 比较返回的磁盘类型是否等于 3
	je	is_disk1            # 如果 ah = 3，说明检测到硬盘，跳转到 is_disk1标签继续处理

no_disk1:
	mov	$INITSEG, %ax
	mov	%ax, %es            # ax = 0x9000→ 这是引导程序的工作区段地址
	mov	$0x0090, %di        # di = 0x0090→ 目标偏移地址 0x90090就是之前代码中保存第二个硬盘参数表的位置
	mov	$0x10, %cx
	mov	$0x00, %ax
	rep
	stosb                   # 将 al（0x00）存储到 es:di di自动递增 1

is_disk1:

# now we want to move to protected mode ...

	cli			# no interrupts allowed !

# first we move the system to it's rightful place

	mov	$0x0000, %ax
	cld			            # 清除方向标志（Direction Flag），确保 movs指令向前移动（si和 di递增
do_move:
	mov	%ax, %es	        # es = 0x0000
	add	$0x1000, %ax        # ax = ax + 0x1000
	cmp	$0x9000, %ax
	jz	end_move            # 如果 ax = 0x9000，跳转到 end_move（循环结束）
	mov	%ax, %ds	        # ds = 0x1000
	sub	%di, %di	        # di = 0x0000
	sub	%si, %si	        # si = 0x0000
	mov $0x8000, %cx        # cx = 0x8000（十进制 32768）→ 要移动的字数 32768个字=65536字节=64KB
	rep
	movsw                   # 从 ds:si复制一个字（2字节）到 es:di si += 2, di += 2 重复 0x8000次
	jmp	do_move

# 为什么需要移动内核？1.腾出低地址空间 实模式下，0x00000-0x003FF是中断向量表 0x00400-0x004FF是 BIOS 数据区
# 这些区域在内核运行时不再需要，可以被覆盖
# 内核的标准位置 Linux 0.11 内核期望从 0x00000开始执行 但引导程序（bootsect）最初将内核加载到 0x10000（避免覆盖自己）
# 切换到保护模式 保护模式下需要重新设置段描述符 将内核放在 0x00000简化了地址映射

end_move:
	mov	$SETUPSEG, %ax	    # ax = 0x9020→ 这是 setup.s 代码所在的地址0x90200
	mov	%ax, %ds
	lidt	idt_48		    # idt_48是一个 6 字节的数据结构，包含IDT的界限和IDT的基址
	lgdt	gdt_48		    # gdt_48也是一个 6 字节的数据结构，包含GDT的界限和GDT的基址
# 实模式下 只能访问1MB的空间（20根地址线） 将1MB划分为16份 每一份大小为64KB
# 也就是说 实模式下 空间是均匀分割的 但是保护模式下 空间不是均匀分割的
# gdt为了描述空间分布而存在的

	inb     $0x92, %al
	orb     $0b00000010, %al
	outb    %al, $0x92

	mov	$0x11, %al		# initialization sequence(ICW1)
					    # ICW4 needed(1),CASCADE mode,Level-triggered
	out	%al, $0x20		# send it to 8259A-1
	.word	0x00eb,0x00eb		# jmp $+2, jmp $+2
	out	%al, $0xA0		# and to 8259A-2
	.word	0x00eb,0x00eb
	mov	$0x20, %al		# start of hardware int's (0x20)(ICW2)
	out	%al, $0x21		# from 0x20-0x27
	.word	0x00eb,0x00eb
	mov	$0x28, %al		# start of hardware int's 2 (0x28)
	out	%al, $0xA1		# from 0x28-0x2F
	.word	0x00eb,0x00eb		#               IR 7654 3210
	mov	$0x04, %al		# 8259-1 is master(0000 0100) --\
	out	%al, $0x21		#				|
	.word	0x00eb,0x00eb		#			 INT	/
	mov	$0x02, %al		# 8259-2 is slave(       010 --> 2)
	out	%al, $0xA1
	.word	0x00eb,0x00eb
	mov	$0x01, %al		# 8086 mode for both
	out	%al, $0x21
	.word	0x00eb,0x00eb
	out	%al, $0xA1
	.word	0x00eb,0x00eb
	mov	$0xFF, %al		# mask off all interrupts for now
	out	%al, $0x21
	.word	0x00eb,0x00eb
	out	%al, $0xA1

	mov	%cr0, %eax	# get machine status(cr0|MSW)
	bts	$0, %eax	# turn on the PE-bit
	mov	%eax, %cr0	# protection enabled

	.equ	sel_cs0, 0x0008 # select for code segment 0 (  001:0 :00)
	ljmp	$sel_cs0, $0	# jmp offset 0 of code segment 0 in gdt

empty_8042:
	.word	0x00eb,0x00eb
	in	$0x64, %al	# 8042 status port
	test	$2, %al		# is input buffer full?
	jnz	empty_8042	# yes - loop
	ret

gdt:
	.word	0,0,0,0

	.word	0x07FF		    # 段界限低16位0x07ff 段界限高4位在字节6的低四位 总界限位0x007FF=2047
	.word	0x0000		    # 段基址低16位0x0000
	.word	0x9A00          # 字节4-5: 0x9A00 (小端存储为00 9A)
                            # 字节4: 0x00 = 段基址中8位
                            # 字节5: 0x9A = 访问权限属性 (1001 1010)
                            # P=1(段在内存) DPL=00(特权级0) S=1(代码/数据段)
                            # Type=1010(E=1可执行 C=0非一致 R=1可读 A=0未访问)
	.word	0x00C0          # 字节6-7: 0x00C0 (小端存储为C0 00)
                  			# 字节6: 0xC0 = 标志+界限高4位 (1100 0000)
                  			# G=1(粒度4KB) D/B=1(32位段) L=0 AVL=0
                  			# 界限高4位=0000
                  			# 字节7: 0x00 = 段基址高8位

# 完整8字节内存布局（物理地址低到高）：
# 偏移  值   字段说明
# 0x00  0xFF   段界限字节0 (0x07FF的低字节)
# 0x01  0x07   段界限字节1 (0x07FF的高字节)
# 0x02  0x00   段基址字节0
# 0x03  0x00   段基址字节1
# 0x04  0x00   段基址字节2 (中8位)
# 0x05  0x9A   [访问字节] P=1 DPL=00 S=1 Type=1010
# 0x06  0xC0   [标志字节] G=1 D/B=1 L=0 AVL=0 界限高4位=0
# 0x07  0x00   段基址字节3 (高8位)

# 计算总结：
# 总段界限 = 0x007FF = 2047 (粒度G=1 -> 实际大小 = (2047+1)*4096 = 8MB)
# 总段基址 = 0x00000000 (从物理地址0开始)
# 选择子 = 0x08 (索引=1, TI=0, RPL=0) -> 内核代码段

    .word	0x07FF		    # 数据段描述符 [0-1]: 段界限低16位 = 0x07FF = 2047
	.word	0x0000		    # 数据段描述符 [2-3]: 段基址低16位 = 0x0000
	.word	0x9200          # 数据段描述符 [4-5]: 0x9200 (小端存储为00 92)
                            # 字节4: 0x00 = 段基址中8位
                            # 字节5: 0x92 = 访问权限属性 (1001 0010)
                            # P=1(段在内存) DPL=00(特权级0) S=1(代码/数据段)
                            # Type=0010(E=0数据段 ED=0向上扩展 W=1可写 A=0未访问)
	.word	0x00C0          # 数据段描述符 [6-7]: 0x00C0 (小端存储为C0 00)
                  			# 字节6: 0xC0 = 标志+界限高4位 (1100 0000)
                  			# G=1(粒度4KB) D/B=1(32位段) L=0 AVL=0
                  			# 界限高4位=0000
                  			# 字节7: 0x00 = 段基址高8位

# 完整8字节内存布局（物理地址低到高）：
# 偏移  值   字段说明
# 0x00  0xFF   段界限字节0 (0x07FF的低字节)
# 0x01  0x07   段界限字节1 (0x07FF的高字节)
# 0x02  0x00   段基址字节0
# 0x03  0x00   段基址字节1
# 0x04  0x00   段基址字节2 (中8位)
# 0x05  0x92   [访问字节] P=1 DPL=00 S=1 Type=0010
# 0x06  0xC0   [标志字节] G=1 D/B=1 L=0 AVL=0 界限高4位=0
# 0x07  0x00   段基址字节3 (高8位)

# 计算总结：
# 总段界限 = 0x007FF = 2047 (粒度G=1 -> 实际大小 = (2047+1)*4096 = 8MB)
# 总段基址 = 0x00000000 (从物理地址0开始)
# 选择子 = 0x10 (索引=2, TI=0, RPL=0) -> 内核数据段

# 对比内核代码段 (0x9A) 和内核数据段 (0x92) 的 Type 字段差异：
# 代码段 Type=1010: 可执行(E=1)、非一致(C=0)、可读(R=1)
# 数据段 Type=0010: 不可执行(E=0)、向上扩展(ED=0)、可写(W=1)

# 两个描述符的关键差异：
# 1. 代码段(0x9A): 可以执行(CPU从此段取指令)，只能读(保护代码不被意外修改)
# 2. 数据段(0x92): 不可执行(防止数据被当作代码执行)，可以读写(存放全局变量等)

idt_48:
	.word	0			# idt limit=0
	.word	0,0			# idt base=0L
gdt_48:
	.word	0x800
	.word   512+gdt, 0x9
print_hex:
    mov $4, %cx          # 3. 设置循环次数：4个十六进制字符
    mov %ax, %dx         # 4. 复制待显示值到 dx

print_digit:
    rol $4, %dx          # 5. dx循环左移4位：第一次显示最高位
    mov $0xe0f, %ax      # 6. ah=0x0e(BIOS打印)，al=0x0f(掩码)
    and %dl, %al         # 7. 取dl的低4位
    add $0x30, %al       # 8. 转为ASCII：0x30+数字
    cmp $0x3a, %al       # 9. 比较是否>=':'
    jl outp              # 10. 如果<':'（即0-9），跳转到显示
    add $0x07, %al       # 11. 否则是A-F，再加7

outp:
    int $0x10            # 12. BIOS显示字符
    loop print_digit     # 13. cx--，循环直到cx=0
    ret                  # 14. 返回

print_nl:
	mov $0xe0d,%ax
	int $0x10
	mov $0xa,%al
	int $0x10
	ret

msg2:
	.byte 13,10
	.ascii "Now we are in setup ..."
	.byte 13,10,13,10

cur:
	.ascii "Cursor POS:"
mem:
	.ascii "Memory SIZE:"
cyl:
	.ascii "KB"
	.byte 13,10,13,10
	.ascii "HD Info"
	.byte 13,10
	.ascii "Cylinders:"
head:
	.ascii "Headers:"
sect:
	.ascii "Secotrs:"
.text
endtext:
.data
enddata:
.bss
endbss:
