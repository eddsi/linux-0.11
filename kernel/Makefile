include ../Makefile.header

LDFLAGS += -r   # 生成可重定位目标文件（不是最终可执行文件）

CFLAGS += -I../include

CPP += -I../include

.c.s:    # C 文件 -> 汇编文件
.s.o:    # 汇编文件 -> 目标文件
.c.o:    # C 文件 -> 目标文件

OBJS = sched.o printk.o vsprintf.o

kernel.o: $(OBJS)
	@$(LD) $(LDFLAGS) -o kernel.o $(OBJS)
	@sync

clean:
	@rm -f core *.o *.a tmp_make keyboard.s
	@for i in *.c;do rm -f `basename $$i .c`.s;done
	@for i in chr_drv blk_drv math; do make clean -C $$i; done

dep:
	@sed '/\#\#\# Dependencies/q' < Makefile > tmp_make
	@(for i in *.c;do echo -n `echo $$i | sed 's,\.c,\.s,'`" "; \
		$(CPP) -M $$i;done) >> tmp_make
	@cp tmp_make Makefile
	@for i in chr_drv blk_drv; do make dep -C $$i; done

### Dependencies:
printk.s printk.o: printk.c ../include/stdarg.h ../include/stddef.h \
  ../include/linux/kernel.h
vsprintf.s vsprintf.o: vsprintf.c ../include/stdarg.h
sched.s sched.o: sched.c ../include/linux/sched.h ../include/linux/head.h \
  ../include/linux/mm.h