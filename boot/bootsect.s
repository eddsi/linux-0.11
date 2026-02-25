.code16
.equ SYSSIZE, 0X3000

# 声明这些符号为全局可见（对外部文件可用）
.global _start, begtext, begdata, begbss, endtext, enddata, endbss

.text
begtext:

.data
begdata:

.bss
begbss:

.text

.equ SETUPLEN, 4        # setup占4个分区
.equ BOOTSEG, 0x07c0    # bootsect的起始地址
.equ INITSEG, 0x9000    # 把bootsect复制到这里
.equ SETUPSEG, 0x9020   # setup的起始地址
.equ SYSSEG, 0x1000     # 操作系统内核的起始地址0x10000 (65536).
.equ ENDSEG, SYSSEG + SYSSIZE

.equ ROOT_DEV, 0x301    # 定义常量ROOT_DEV为0x301，表示根设备号
ljmp $BOOTSEG, $_start  # $表示立即数 ljmp a,b表示将cs设置为a 将ip设置为b CS:IP=BOOTSEG:_start)

_start:
	mov	$BOOTSEG, %ax	# 将ds段寄存器设置为0x7C0。此时代码位于物理地址0x7C00
	mov	%ax, %ds
	mov	$INITSEG, %ax	# 将es段寄存器设置为0x9000，这是目标地址
	mov	%ax, %es
	mov	$256, %cx		# 设置CX为256 准备移动256个字（word，16位）也就是512个字节
	sub	%si, %si		# 将SI寄存器清零 源地址址 DS:SI = 0x07C0:0x0000 = 物理地址0x7C00
    sub %di, %di        # 将DI寄存器清零 目标地址 ES:DI = 0x9000:0x0000 = 物理地址0x90000
	rep					# 重复执行movsw指令，每次移动1个字（2字节），共移动256次
	movsw				# 总计移动512字节，即整个引导扇区从0x7C00复制到0x90000。从内存[ds:si]处移动cx个字到[es:di]处
	ljmp	$INITSEG, $go	#远跳转到新位置。CS被设置为0x9000，IP设置为go标签的偏移地址。代码现在在0x90000处执行

go:	mov	%cs, %ax		# 将ds，es，ss都设置成0x9000
	mov	%ax, %ds
	mov	%ax, %es
	mov	%ax, %ss
	mov	$0xFF00, %sp    # 抽象出一个栈 栈顶物理地址为 [ss:sp]=0x9000:0xff00=0x9ff00

load_setup:
	mov	$0x0000, %dx		# DH=0(磁头号) DL=0(驱动器号 0表示第一个软驱)
	mov	$0x0002, %cx		# CH=0 CL=2 磁道号0 扇区号2 软盘扇区号从1开始计数，所以扇区2是物理上的第2个扇区
	mov	$0x0200, %bx		# ES:BX=0x9000:0x0200=物理地址0x90200,为什么是0x90200呢 因为引导扇区从0x90000开始
	                        # 占512个字节(0x0200) 0x90000-0x901ff 所以从0x90200开始存放setup
	.equ AX,0x0200+SETUPLEN # SETUPLEN是一个常量 通常为4 setup模块占用4个扇区
	mov     $AX, %ax		# mov 0x0204,%ax ah=0x02(BIOS读磁盘功能号) al=0x04(要读取的扇区数)
	int	$0x13			    # read it
	jnc	ok_load_setup		# 检查进位标志（CF）。如果CF=0（读取成功），跳转到ok_load_setup
	mov	$0x0000, %dx        # 磁盘读取失败时的恢复操作 DL=0x00（驱动器0）
	mov	$0x0000, %ax		# AH=0x00（磁盘复位功能）
	int	$0x13
	jmp	load_setup

#BIOS INT 0x13 AH=0x08 返回值：
#DL = 系统中软盘驱动器数量
#DH = 最大磁头号（从0开始）
#CH = 最大柱面号/磁道号的低8位
#CL[7:6] = 最大柱面号的高2位，CL[5:0] = 每磁道扇区数
#ES:DI = 驱动器参数表地址
ok_load_setup:
	mov	$0x00, %dl          # 设置DL=0x00，指定驱动器0 第一个软驱
	mov	$0x0800, %ax		# 设置AH=0x08（BIOS获取磁盘参数功能号），AL=0x00
	int	$0x13               # 调用BIOS 0x13中断的08号功能，获取磁盘参数
	mov	$0x00, %ch          # 将CH清零。这里可能是因为返回值中的CH已经是最大柱面号，但代码需要处理它
	mov	%cx, %cs:sectors+0	# 将CX寄存器的值存储到cs:sectors内存位置
	mov	$INITSEG, %ax       # 重新设置ES为INITSEG（0x9000），恢复ES指向引导扇区
	mov	%ax, %es

    mov	$0x03, %ah		    # 调用BIOS INT 0x10 AH=0x03功能，读取当前光标位置
	xor	%bh, %bh            # BH=0x00：第0页（显示页面）
	int	$0x10               # 返回值 DH=行号（0-based） DL=列号（0-based） CX=光标大小

	mov	$30, %cx
	mov	$0x0007, %bx		# page 0, attribute 7 (normal)
	mov $msg1, %bp
	mov	$0x1301, %ax		# 设置INT 0x10功能参数 AH=0x13：写字符串功能 AL=0x01：写模式标志
	int	$0x10

	mov	$SYSSEG, %ax
    mov	%ax, %es

    call	read_it
    call	kill_motor
	#seg cs
	mov	%cs:root_dev+0, %ax
	cmp	$0, %ax
	jne	root_defined
	#seg cs
	mov	%cs:sectors+0, %bx
	mov	$0x0208, %ax		# /dev/ps0 - 1.2Mb
	cmp	$15, %bx
	je	root_defined
	mov	$0x021c, %ax		# /dev/PS0 - 1.44Mb
	cmp	$18, %bx
	je	root_defined
undef_root:
	jmp undef_root
root_defined:
	#seg cs
	mov	%ax, %cs:root_dev+0

	ljmp	$SETUPSEG, $0

sread:	.word 1+ SETUPLEN
head:	.word 0
track:	.word 0

read_it:
	mov	%es, %ax
	test $0x0fff, %ax       # 测试AX的低12位是否全为0（$0x0fff是0b0000 1111 1111 1111）
die:                        # ES必须与64KB对齐 物理地址%65536=0 => (ES << 4)%65536=0 => ES<< 4的低16位必须全为0
    jne die                 # ES 的低12位必须全为0（因为左移4位）
	xor 	%bx, %bx		# bx=0

rp_read:
	mov 	%es, %ax
 	cmp 	$ENDSEG, %ax	# 比较AX和ENDSEG常量
	jb	ok1_read            # 如果AX < ENDSEG（无符号比较），跳转到ok1_read继续读取
	ret

ok1_read:
	mov	%cs:sectors+0, %ax  # 从 [%cs:sectors] 处读取一个字（16位）数据 cs=0x9000
	sub	sread, %ax          # 用 ax减去已读扇区数，结果存回 ax 此时 ax= 剩余待读的扇区数
	mov	%ax, %cx            # 将剩余扇区数从 ax复制到 cx (常用于计数)
	shl	$9, %cx             # 一个扇区通常为 512 字节（2^9），左移 9 位相当于 cx = 剩余扇区数 * 512，即剩余字节数
	add	%bx, %cx            # cx = 剩余字节数 + 当前偏移，即计算读取后缓冲区的最终位置
	jnc 	ok2_read        # 如果上一条 add指令没有产生进位（即加法结果未超过 16 位无符号数范围 0xFFFF），则跳转
                            # 无进位说明缓冲区偏移未溢出（仍在当前段内），可以继续读取
	je 	ok2_read            # 如果上一条 add结果等于零（可能已无剩余数据），也跳转到 ok2_read
	xor 	%ax, %ax        # 将 ax清零（ax = 0）
	sub 	%bx, %ax        # ax = 0 - bx，即 ax = -bx（16 位有符号数取负）实际上是计算 ax = 0x10000 - bx 无符号视角
	shr 	$9, %ax         # ax = (0x10000 - bx) / 512 计算当前段内剩余空间还能容纳多少扇区的数据（防止跨段）

ok2_read:
	call 	read_track
	mov 	%ax, %cx
	add 	sread, %ax
	cmp 	%cs:sectors+0, %ax
	jne 	ok3_read
	mov 	$1, %ax
	sub 	head, %ax
	jne 	ok4_read
	incw    track
ok4_read:
	mov	%ax, head
	xor	%ax, %ax
ok3_read:
	mov	%ax, sread
	shl	$9, %cx
	add	%cx, %bx
	jnc	rp_read
	mov	%es, %ax
	add	$0x1000, %ax
	mov	%ax, %es
	xor	%bx, %bx
	jmp	rp_read

read_track:
	push	%ax             # SS:SP = 0x9000:0xFF00 SP - 2 = 0xFEFE 将AX写入 0x9FEFE
	push	%bx             # SS:SP = 0x9000:0xFEFE SP - 2 = 0xFEFC 将BX写入 0x9FEFC
	push	%cx             # SS:SP = 0x9000:0xFEFC SP - 2 = 0xFEFA 将CX写入 0x9FEFA
	push	%dx             # SS:SP = 0x9000:0xFEFA SP - 2 = 0xFEF8 将DX写入 0x9FEF8
	mov	track, %dx
	mov	sread, %cx          # 将 sread（已读扇区数）加载到 cx
	inc	%cx                 # 已读扇区数 + 1→ 计算本次要读的起始扇区号 因为扇区号从1开始计数
	mov	%dl, %ch            # dl是 track的低8位 这是 BIOS 中断要求的磁道号低8位
	mov	head, %dx           # 将 head（磁头号）加载到 dx
	mov	%dl, %dh            # dh = head，这是 BIOS 中断要求的磁头号
	mov	$0, %dl             # dl = 0→ 驱动器号（通常 0 表示第一个软驱 A:）
	and	$0x0100, %dx
	mov	$2, %ah
	int	$0x13
	jc	bad_rt              # 如果读取失败（进位标志 CF=1），跳转到错误处理 bad_rt
	pop	%dx
	pop	%cx
	pop	%bx
	pop	%ax
	ret

bad_rt:	mov	$0, %ax
	mov	$0, %dx
	int	$0x13
	pop	%dx
	pop	%cx
	pop	%bx
	pop	%ax
	jmp	read_track

kill_motor:
	push	%dx
	mov	$0x3f2, %dx
	mov	$0, %al
	outsb                   # 将 al中的一个字节（这里是 0）输出到 dx指定的 I/O 端口 0x3f2
	pop	%dx
	ret

sectors:
	.word 0

msg1:
	.byte 13,10
	.ascii "WhatOS is booting ..."
	.byte 13,10,13,10

	.org 508

root_dev:
	.word ROOT_DEV

boot_flag:
	.word 0xAA55

	.text
	endtext:
	.data
	enddata:
	.bss
	endbss:
