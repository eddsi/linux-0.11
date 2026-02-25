include ../../Makefile.header

CFLAGS	+= -I../../include
CPP	+= -I../../include

.c.s:
	@$(CC) $(CFLAGS) \
	-S -o $*.s $<
.s.o:
	@$(AS) -o $*.o $<
.c.o:
	@$(CC) $(CFLAGS) \
	-c -o $*.o $<

OBJS  = tty_io.o

chr_drv.a: $(OBJS)
	@$(AR) rcs chr_drv.a $(OBJS)
	sync

keyboard.s: kb.S ../../include/linux/config.h
	@$(CPP) kb.S -o keyboard.s

clean:
	@rm -f core *.o *.a tmp_make keyboard.s
	@for i in *.c;do rm -f `basename $$i .c`.s;done

dep:
	@sed '/\#\#\# Dependencies/q' < Makefile > tmp_make
	@(for i in *.c;do echo -n `echo $$i | sed 's,\.c,\.s,'`" "; \
		$(CPP) -M $$i;done) >> tmp_make
	@cp tmp_make Makefile

### Dependencies:
tty_io.s tty_io.o: tty_io.c \
  ../../include/linux/tty.h