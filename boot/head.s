.text
.globl idt,gdt,pg_dir,tmp_floppy_area
pg_dir:
.globl startup_32
startup_32:
	movl $0x10,%eax         # movl 32位移动 清除EAX高16位 立即数0x10 内核数据段选择子
	mov %ax,%ds             # ds数据段 es附加段 fs额外段1 gs额外段2
	mov %ax,%es
	mov %ax,%fs
	mov %ax,%gs
    lss stack_start,%esp    # lss mem, reg 从 stack_start处读取 6 字节
                            # 低 4 字节 → ESP 寄存器 高 2 字节 → SS 寄存器
    call setup_idt
    call setup_gdt
	movl $0x10,%eax		# reload all the segment registers
	mov %ax,%ds		# after changing gdt. CS was already
	mov %ax,%es		# reloaded in 'setup_gdt'
	mov %ax,%fs
	mov %ax,%gs
	lss stack_start,%esp

	xorl %eax,%eax
1:	incl %eax		# check that A20 really IS enabled
	movl %eax,0x000000	# loop forever if it isn't
	cmpl %eax,0x100000
	je 1b

	movl %cr0,%eax		# check math chip
	andl $0x80000011,%eax	# Save PG,PE,ET
/* "orl $0x10020,%eax" here for 486 might be good */
	orl $2,%eax		# set MP
	movl %eax,%cr0
	call check_x87
	jmp after_page_tables

check_x87:
	fninit                  # 将 FPU 重置为默认状态
	fstsw %ax               # 将 FPU 状态字 存储到指定寄存器
	cmpb $0,%al
	je 1f			        # 向前查找标签1
	movl %cr0,%eax
	xorl $6,%eax		/* reset MP, set EM */
	movl %eax,%cr0
	ret
.align 2
1:	.byte 0xDB,0xE4		/* fsetpm for 287, ignored by 387 */
	ret

setup_idt:
	lea ignore_int,%edx     # load effective address of ignore_int
	                        # 假设ignore_int地址为0x00123456 此时edx=0x00123456
                            # -------------------------------
                            # | 0x00 | 0x12 | 0x34 | 0x56 |
                            # -------------------------------
                            # 31-24  23-16  15-8    7-0
                            #（高字节）            （低字节）
	movl $0x00080000,%eax   # 高16位 = 0x0008 段选择子 低16位 (ax) = 0x0000 处理程序偏移低16位
	movw %dx,%ax		    # 将edx段低16位复制到eax的低16位 eax=0x00083456
	movw $0x8E00,%dx        # edx=0x00128E00
	# 64位中断门描述符
    # =======================================================================
    # 高32位 (来自 %edx)                 | 低32位 (来自 %eax)
    # -----------------------------------------------------------------------
    # | 0x00 | 0x12 | 0x8E | 0x00 |     | 0x00 | 0x08 | 0x34 | 0x56 |
    # =======================================================================
    #   63-56  55-48  47-40  39-32        31-24  23-16  15-8    7-0
    # CPU通过此中断门调用时，1.用段选择子 0x0008从GDT中取出内核代码段基址;
    # 2.将基址 + 偏移量 0x00123456得到线性地址;
    # 3.跳转到该地址执行 ignore_int函数 这样就完成了一个IDT条目的设置

	lea idt,%edi            # 假设idt是0x00001000
	mov $256,%ecx           # 设置循环计数器，256对应 256个中断向量（x86标准）
rp_sidt:
	movl %eax,(%edi)        # 将eax(描述符低4字节)写入内存0x00001000处
	                        # [ 0x56 ][ 0x34 ][ 0x08 ][ 0x00 ]  <- 小端序存储
                            # 0x1000  0x1001  0x1002  0x1003
    movl %edx,4(%edi)       # 4(%edi)表示：以 %edi寄存器中的值为基地址，再加上 4 字节的偏移，得到的目标地址是 %edi + 4。
    # 地址     字节
    # 0x1000: 0x56      // 偏移量低字节 (0x56)
    # 0x1001: 0x34      // 偏移量次低字节 (0x34)
    # 0x1002: 0x08      // 段选择子低字节 (0x08)
    # 0x1003: 0x00      // 段选择子高字节 (0x00)
    # 0x1004: 0x00      // 属性字节1 (0x00)
    # 0x1005: 0x8E      // 属性字节2 (0x8E) - 这里是关键属性!
    # 0x1006: 0x12      // 偏移量次高字节 (0x12)
    # 0x1007: 0x00      // 偏移量高字节 (0x00)
	addl $8,%edi        # 将 %edi增加8，指向下一个IDT条目
	dec %ecx
	jne rp_sidt         # 如果 %ecx ≠ 0，跳回 rp_sidt继续循环
	lidt idt_descr      # 将 idt_descr处的6字节数据加载到IDTR寄存器
	ret

setup_gdt:
	lgdt gdt_descr
	ret

.org 0x1000
pg0:

.org 0x2000
pg1:

.org 0x3000
pg2:

.org 0x4000
pg3:

.org 0x5000

tmp_floppy_area:
	.fill 1024,1,0
	
after_page_tables:
	pushl $0		# These are the parameters to main :-)
	pushl $0
	pushl $0
	pushl $L6		# return address for main, if it decides to.
	pushl $main
	jmp setup_paging
L6:
	jmp L6
int_msg:
	.asciz "Unknown interrupt\n\r"
.align 2
ignore_int:                 # 为所有中断提供一个安全的默认处理函数
	pushl %eax
	pushl %ecx
	pushl %edx
	push %ds
	push %es
	push %fs
	movl $0x10,%eax         # 索引值16（二进制 00010_0_00，即索引2，TI=0，RPL=0）对应内核数据段选择子
	mov %ax,%ds
	mov %ax,%es
	mov %ax,%fs
	pushl $int_msg
	call printk
	popl %eax
	pop %fs
	pop %es
	pop %ds
	popl %edx
	popl %ecx
	popl %eax
	iret

.align 2
setup_paging:
	movl $1024*5,%ecx		# 1个页目录(1024个条目)和4个页表(1024个条目)
	xorl %eax,%eax
	xorl %edi,%edi			# rep 重复执行后面的指令ecx次 store string doubleword
	cld;rep;stosl           # 将eax的值存储到[edi]处 然后edi加4
	movl $pg0+7,pg_dir		# pg0页表的物理地址加上标志位 7的值，作为页目录的第一个条目
	movl $pg1+7,pg_dir+4    # 0x07（二进制 111b）= P（Present，存在位） + R/W（可读可写 + U/S（用户级可访问）
	movl $pg2+7,pg_dir+8
	movl $pg3+7,pg_dir+12
	movl $pg3+4092,%edi     # %edi指向第4个页表（pg3）的最后一个页表项（第1023项）的地址。这个地址将被用作 stosl指令的目的地址
	movl $0xfff007,%eax		# 初始设计映射 16MB内存，物理地址从 0x00000000到 0x00ffffff。
                            # 16MB = 0x1000000字节。
                            # 最后一个页的起始地址是 0x1000000 - 4096 = 0xFFF000（16MB减去一个页的大小4KB）。
                            # 加上标志位 7，得到 0xFFF007
	std                     # set direction flag DF=1 字符串指令（如 stosl）会递减指针（EDI - 4）

1:	stosl			        # 将 %eax中的值（0xFFF007）存储到 [%edi]（当前指向 pg3+4092，即最后一个页表项）
	subl $0x1000,%eax       # 逆向遍历物理页框 内存按 4KB 页管理 每次 %eax减 0x1000(4096) 意味着上一个物理页的基地址
	jge 1b
	cld
	xorl %eax,%eax		    # pg_dir位于0x00000
	movl %eax,%cr3		    # cr3是 页目录基址寄存器
	movl %cr0,%eax          # cr0是控制寄存器 准备修改cr0中的某些控制位 特别是分页启用位
	orl $0x80000000,%eax
	movl %eax,%cr0
	ret

.align 2
.word 0
idt_descr:
	.word 256*8-1		# idt contains 256 entries
	.long idt
.align 2
.word 0
gdt_descr:
	.word 256*8-1		# so does gdt (not that that's any
	.long gdt		# magic number, but it works for me :^)

	.align 8
idt:	.fill 256,8,0   # .fill COUNT, SIZE, VALUE 重复次数 大小 值

gdt:	.quad 0x0000000000000000	/* NULL descriptor */
	.quad 0x00c09a0000000fff	/* 16Mb */
	.quad 0x00c0920000000fff	/* 16Mb */
	.quad 0x0000000000000000	/* TEMPORARY - don't use */
	.fill 252,8,0			/* space for LDT's and TSS's etc */
