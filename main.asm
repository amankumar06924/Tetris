global _start

section .bss
 cursor_buffer resb 8
 board         resb 200
 input_buffer  resb 1
 input_state   resb 1 ;; it track how many bytes of an arrow-key sequence we have received
 original_termios resb 60
 raw_termios      resb 60
 current_time resq 2
 frame_sleep resq 2
section .data
  upper_line db "====================",10
  upper_line_len equ $- upper_line
  message   db "     TETRIS         " ,10
  message_len equ $- message
  lower_line db"====================" ,10
  lower_line_len equ $- lower_line
  hide_cursor db 27,"[?25l"
  hide_cursor_len equ $- hide_cursor
  show_cursor db 27,"[?25h"
  show_cursor_len equ $- show_cursor
  clear_screen db 27,"[2J"
  clear_screen_len equ $-clear_screen
  move_curser_to_top db 27,"[H"  
  move_curser_to_top_len equ $-move_curser_to_top
  dot db "  "
  dot_len equ $- dot
  block db "[]"
  block_len equ $- block
  new_line db 10
  new_line_len equ $- new_line
  border_char db "#"
  border_char_len equ $ - border_char
  top_bottom_wall db "######################",10
  top_bottom_len equ $ - top_bottom_wall
  current_piece dq T_piece
  current_row dq 5
  current_col dq 3
  game_running db 1
  black_background db 27,"[40m"
  bg_len equ $- black_background
  last_gravity_time dq 0
  gravity_interval  dq 500000000
  score dq 0
I_piece:
    db 0,0,0,0
    db 1,1,1,1
    db 0,0,0,0
    db 0,0,0,0
L_piece:
    db 0,0,1,0
    db 1,1,1,0
    db 0,0,0,0
    db 0,0,0,0
O_piece:
    db 0,1,1,0
    db 0,1,1,0
    db 0,0,0,0
    db 0,0,0,0
T_piece:
    db 0,1,0,0
    db 1,1,1,0
    db 0,0,0,0
    db 0,0,0,0
S_piece:
    db 0,1,1,0
    db 1,1,0,0
    db 0,0,0,0
    db 0,0,0,0
Z_piece:
    db 1,1,0,0
    db 0,1,1,0
    db 0,0,0,0
    db 0,0,0,0
J_piece:
    db 1,0,0,0
    db 1,1,1,0
    db 0,0,0,0
    db 0,0,0,0
piece_list:
    dq I_piece,L_piece,O_piece,T_piece
    dq S_piece,Z_piece, J_piece
piece_index dq 0

section .text

sleep_frame:
    ; tv_sec = 0
    mov qword [rel frame_sleep], 0
    ; tv_nsec = 16 milliseconds
    mov qword [rel frame_sleep + 8], 16000000
    ; nanosleep(&frame_sleep, NULL)
    mov eax, 35
    lea rdi, [rel frame_sleep]
    xor esi, esi
    syscall
    ret
get_time_ns:
    ; clock_gettime(CLOCK_MONOTONIC, &current_time)
    mov rax, 228
    mov rdi, 1
    lea rsi, [rel current_time]
    syscall
    test rax, rax
    js .error
    ; Calculate tv_sec * 1,000,000,000
    mov rax, [rel current_time]
    mov rcx, 1000000000
    imul rax, rcx
    add rax, [rel current_time + 8]
    ret
.error:
    ret

init_gravity_timer:
    sub rsp, 8
    call get_time_ns
    add rsp, 8
    test rax, rax
    js .error
    mov [rel last_gravity_time], rax
    xor eax, eax
    ret
.error:
    ret


update_gravity:
    sub rsp, 8
    call get_time_ns
    test rax, rax
    js .done
    mov rcx, [rel last_gravity_time]
    sub rax, rcx
    cmp rax, [rel gravity_interval]
    jb .done
    call can_move_down
    test rax, rax
    jz .piece_landed
    call move_down
    jmp .gravity_done
.piece_landed:
    call lock_piece
    call clear_lines
    call spawn_piece
    call can_place_piece
    test rax, rax
    jz .game_over
    jmp .gravity_done
.game_over:
    mov byte [rel game_running], 0
    jmp .gravity_done
.gravity_done:
    call get_time_ns
    test rax, rax
    js .done
    mov [rel last_gravity_time], rax
.done:
    add rsp, 8
    ret

enable_raw_mode:
mov rax,16 ; ioctl
mov rdi,0
mov rsi,0x5401 ;TCGETS, give me the current terminal setting
lea rdx,[rel original_termios]
syscall
test rax,rax 
js .error ;; check rax is sign if negative means error
lea rsi,[rel original_termios]
lea rdi,[rel raw_termios]
mov rcx,60
cld       ;; clear the direction flag
rep movsb ;; copies 60 bytes , copies one byte from RSI to RDI
and dword [rel raw_termios+12],0xFFFFFFF5 ;disable ICANON and ECHO
mov byte [rel raw_termios+22],0 ;;configure VTIME and VMIN
mov byte [rel raw_termios+23],0 ;; chance to 0 to become non blocking, if VMIN=1 and VTIME=0 its blocking
mov rax, 16
mov rdi, 0
mov rsi, 0x5402 ;; TCSETS, apply setting
lea rdx, [rel raw_termios]
syscall
test rax, rax
js .error
xor eax, eax
ret
.error:
ret
disable_raw_mode:
 mov rax, 16                  ; ioctl
    mov rdi, 0                   ; stdin
    mov rsi, 0x5402              ; TCSETS
    lea rdx, [rel original_termios]
    syscall
    ret

print_string:
    mov rax, 1
    mov rdx, rsi
    mov rsi, rdi
    mov rdi, 1
    syscall
    ret
read_input:
    mov rax, 0
    mov rdi, 0
    lea rsi, [rel input_buffer]
    mov rdx, 1
    syscall
    ret

process_input:
    sub rsp, 8
    call read_input
    cmp rax, 1
    jne .done
    movzx eax, byte [rel input_buffer]
    cmp byte [rel input_state], 0
    je .normal_input
    cmp byte [rel input_state], 1
    je .escape_received
    cmp eax, 68
    je .left
    cmp eax, 67
    je .right
    cmp eax, 66
    je .down
    cmp eax, 65
    je .up
    mov byte [rel input_state], 0
    jmp .done
.normal_input:
    cmp eax, 'q'
    je .quit
    cmp eax, 27
    je .escape
    jmp .done
.escape:
    mov byte [rel input_state], 1
    jmp .done
.escape_received:
    cmp eax, 91
    je .bracket_received
    mov byte [rel input_state], 0
    jmp .done
.bracket_received:
    mov byte [rel input_state], 2
    jmp .done
.left:
    mov byte [rel input_state], 0
    call move_left
    jmp .done
.right:
    mov byte [rel input_state], 0
    call move_right
    jmp .done
.down:
    mov byte [rel input_state], 0
    call move_down
    jmp .done
.up:
    mov byte [rel input_state], 0
    jmp .done
.quit:
    mov byte [rel game_running], 0
    mov byte [rel input_state], 0
.done:
    add rsp, 8
    ret

clear_screen_window:
    sub rsp, 8   ;  for stack aligment, why? before making another function call we should do stack aligment
    lea rdi, [rel clear_screen]
    mov rsi, clear_screen_len
    call print_string
    lea rdi, [rel move_curser_to_top]
    mov rsi, move_curser_to_top_len
    call print_string
    add rsp, 8
    ret

set_cursor:
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi             
    lea rbx, [rel cursor_buffer]

    mov byte [rbx], 27
    mov byte [rbx+1], '['
    add rbx, 2
    mov rax, r12
    call append_number
    mov byte [rbx], ';'
    inc rbx
    mov rax, r13
    call append_number
    mov byte [rbx], 'H'
    inc rbx
    lea rdi, [rel cursor_buffer]
    lea rsi, [rbx]
    sub rsi, rdi
    call print_string
    pop r13
    pop r12
    pop rbx
    ret
append_number:
    xor rdx, rdx
    mov rcx, 10
    div rcx
    test rax, rax
    jnz .two_digits
    add dl, '0'
    mov [rbx], dl
    inc rbx
    ret

.two_digits:
    mov r8, rdx
    add al, '0'
    mov [rbx], al
    inc rbx
    add r8b, '0'
    mov [rbx], r8b
    inc rbx
    ret
initialize_board:
    lea rsi, [rel board]
    xor rcx,rcx
    loop_start:
    cmp rcx, 200
    jge loop_end
    mov byte [rsi],0
    inc rsi
    inc rcx
    jmp loop_start
    loop_end:
     ret


set_cell:
    mov rax, rdi
    imul rax,10
    add rax, rsi
    lea r8, [rel board]
    add rax , r8
    mov byte [rax] , dl
    ret
get_cell:
    mov rax,rdi
    imul rax,10
    add rax,rsi
    lea r8,[rel board]
    add rax,r8
    movzx eax, byte [rax]
    ret
get_piece_cell:
    mov rax, rsi
    imul rax, 4
    add rax, rdx
    add rax, rdi
    movzx eax, byte [rax]
    ret

render_active_piece:
    push rbx ; active piece address
    push r12 ; local row
    push r13 ; current board row
    push r14 ; current board col
    push r15 ; local column
    mov rbx, [rel current_piece]
    mov r13, [rel current_row]
    mov r14, [rel current_col]
    xor r12d, r12d
.row_loop:
    cmp r12, 4
    jge .done
    xor r15d, r15d
.col_loop:
    cmp r15, 4
    jge .next_row
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r15
    call get_piece_cell
    test rax, rax
    jz .skip_cell
    mov rdi, r13
    add rdi, r12
    mov rsi, r14
    add rsi, r15
    imul rsi, 2 
    add rsi, 2
    add rdi, 2
    call set_cursor
    lea rdi, [rel block]
    mov rsi, block_len
    call print_string
.skip_cell:
    inc r15
    jmp .col_loop
.next_row:
    inc r12
    jmp .row_loop
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
;; may be 
can_move_left:
    push rbx
    push r12
    push r13
    push r14
    push rbp
    mov rbx, [rel current_piece]
    mov r12, [rel current_col]
    mov rbp, [rel current_row]
    xor r13d, r13d
.iterate_current_piece_row:
    cmp r13, 4
    jge .can_move
    xor r14d, r14d
.iterate_current_piece_col:
    cmp r14, 4
    jge .next_row
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call get_piece_cell
    test rax, rax
    jz .next_col
    mov rax, r12
    add rax, r14
    dec rax
    test rax, rax
    js .cannot_move
    mov rdi, rbp 
    add rdi, r13
    mov rsi, rax
    call get_cell 
    cmp rax, 1 
    je .cannot_move
.next_col:
    inc r14
    jmp .iterate_current_piece_col
.next_row:
    inc r13
    jmp .iterate_current_piece_row
.cannot_move:
    xor eax, eax
    jmp .return
.can_move:
    mov eax, 1
.return:
    pop rbp
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

can_move_right:
    push rbx
    push r12
    push r13
    push r14
    push rbp
    mov rbx, [rel current_piece]
    mov r12, [rel current_col]
    mov rbp, [rel current_row]
    xor r13d, r13d
.iterate_current_piece_row:
    cmp r13, 4
    jge .can_move
    xor r14d, r14d
.iterate_current_piece_col:
    cmp r14, 4
    jge .next_row
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call get_piece_cell
    test rax, rax
    jz .next_col
    mov rax, r12
    add rax, r14
    inc rax
    cmp rax,10
    jge .cannot_move
    mov rdi, rbp
    add rdi, r13
    mov rsi, rax
    call get_cell
    cmp rax, 1
    je .cannot_move
.next_col:
    inc r14
    jmp .iterate_current_piece_col
.next_row:
    inc r13
    jmp .iterate_current_piece_row
.cannot_move:
    xor eax, eax
    jmp .return
.can_move:
    mov eax, 1
.return:
    pop rbp
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

can_move_down:
    push rbx
    push r12
    push r13
    push r14
    push rbp
    mov rbx, [rel current_piece]
    mov r12, [rel current_row]
    mov rbp, [rel current_col] 
    xor r13d, r13d
.iterate_current_piece_row:
    cmp r13, 4
    jge .can_move
    xor r14d, r14d
.iterate_current_piece_col:
    cmp r14, 4
    jge .next_row
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call get_piece_cell
    test rax, rax
    jz .next_col
    mov rax, r12
    add rax, r13
    inc rax
    cmp rax, 20
    jge .cannot_move
    mov rdi, rax ; target row
    mov rsi, rbp ; current col store in rsi
    add rsi, r14 ; current_col + local col
    call get_cell ; call get cell function
    cmp rax, 1 ; check if get_cell function return 1
    je .cannot_move ; if 1 movement block
.next_col:
    inc r14
    jmp .iterate_current_piece_col
.next_row:
    inc r13
    jmp .iterate_current_piece_row
.cannot_move:
    xor eax, eax
    jmp .return
.can_move:
    mov eax, 1
.return:
    pop rbp
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

render_grid:
    push r12
    push r15
    sub rsp, 8
    lea rdi, [rel top_bottom_wall]
    mov rsi, top_bottom_len
    call print_string
    mov r12, 0 ; row
.loop_start:
    cmp r12, 20
    jge .loop_end
    lea rdi, [rel border_char]
    mov rsi, border_char_len
    call print_string
    mov r15, 0          ; column
.loop_start2:
    cmp r15, 10
    jge .next_row
    mov rdi, r12
    mov rsi, r15
    call get_cell
    cmp rax, 0
    je .if
    jne .else
.if:
    ;lea rdi, [rel black_background]
    lea rdi, [rel dot]
    mov rsi, dot_len
    ;mov rsi, bg_len
    call print_string
    jmp .col_done
.else:
    lea rdi, [rel block]
    mov rsi, block_len
    call print_string
    jmp .col_done
.col_done:
    inc r15       
    jmp .loop_start2
.next_row:
    lea rdi, [rel border_char]
    mov rsi, border_char_len
    call print_string
    lea rdi, [rel new_line]
    mov rsi, new_line_len
    call print_string
    inc r12
    jmp .loop_start
.loop_end:
    lea rdi, [rel top_bottom_wall]
    mov rsi, top_bottom_len
    call print_string
    add rsp, 8
    pop r15
    pop r12
    ret

move_left:
sub rsp, 8
call can_move_left
test rax,rax
jz .done
dec qword [rel current_col]
.done:
add rsp, 8
ret

move_right:
sub rsp,8
call can_move_right
test rax, rax
jz .done
inc qword [rel current_col]
.done:
add rsp,8
ret

move_down:
sub rsp,8
call can_move_down
test rax, rax
jz .done
inc qword [rel current_row]
.done:
add rsp,8
ret

game_loop:
sub rsp , 8
.loop:
    cmp byte [rel game_running], 0
    je .exit
    call process_input
    call update_gravity
    call clear_screen_window
    call render_grid
    call render_active_piece
    call sleep_frame
    jmp .loop
.exit:
    add rsp , 8
    ret

lock_piece:
    push rbx
    push r12
    push r13
    push r14
    push rbp
    mov rbx, [rel current_piece]
    mov r12, [rel current_row]
    mov rbp, [rel current_col]
    xor r13d, r13d
.iterate_current_piece_row:
    cmp r13, 4
    jge .return
    xor r14d, r14d
.iterate_current_piece_col:
    cmp r14, 4
    jge .next_row
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call get_piece_cell
    test rax, rax
    jz .next_col
    mov rdi, r12
    add rdi, r13
    mov rsi, rbp 
    add rsi, r14
    mov rdx, 1
    call set_cell 
.next_col:
    inc r14
    jmp .iterate_current_piece_col
.next_row:
    inc r13
    jmp .iterate_current_piece_row
.return:
    pop rbp
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

spawn_piece:
    push rbx
    push r12
    mov r12, [rel piece_index]
    lea rbx, [rel piece_list]
    mov rax, [rbx + r12 * 8]
    mov [rel current_piece], rax
    mov qword [rel current_row], 0
    mov qword [rel current_col], 3
    inc r12
    cmp r12, 7
    jl .save_index
    xor r12d, r12d
.save_index:
    mov [rel piece_index], r12
    pop r12
    pop rbx
    ret

can_place_piece:
    push rbx
    push r12
    push r13
    push r14
    push rbp
    mov rbx, [rel current_piece]
    mov r12, [rel current_row]
    mov rbp, [rel current_col]
    xor r13d, r13d
.row_loop:
    cmp r13, 4
    jge .can_place
    xor r14d, r14d
.col_loop:
    cmp r14, 4
    jge .next_row
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call get_piece_cell
    test rax, rax
    jz .next_col
    mov rdi, r12
    add rdi, r13
    cmp rdi, 0
    jl .cannot_place
    cmp rdi, 20
    jge .cannot_place
    mov rsi, rbp
    add rsi, r14
    cmp rsi, 0
    jl .cannot_place
    cmp rsi, 10
    jge .cannot_place
    call get_cell
    cmp rax, 1
    je .cannot_place
.next_col:
    inc r14
    jmp .col_loop
.next_row:
    inc r13
    jmp .row_loop
.can_place:
    mov eax, 1
    jmp .return
.cannot_place:
    xor eax, eax
.return:
    pop rbp
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
clear_lines:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, 19
.row_loop:
    cmp rbx, 0
    jl .done
    xor r12d, r12d
    mov r14, rbx
    imul r14, 10
    lea r15, [rel board]
.check_row:
    cmp r12, 10
    jge .row_checked
    mov rax, r14
    add rax, r12
    cmp byte [r15 + rax], 1
    jne .row_not_full
    inc r12
    jmp .check_row
.row_checked:
    mov r13, rbx
.shift_rows:
    cmp r13, 0
    jle .clear_top_row
    mov rax, r13
    imul rax, 10
    mov rcx, r13
    dec rcx
    imul rcx, 10
    mov rdi, r15
    add rdi, rax
    mov rsi, r15
    add rsi, rcx
    mov ecx, 10
    cld
    rep movsb
    dec r13
    jmp .shift_rows
.clear_top_row:
    mov rdi, r15
    mov ecx, 10
    xor eax, eax
    rep stosb
    add qword [rel score], 100
    jmp .row_loop
.row_not_full:
    dec rbx
    jmp .row_loop
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

_start:
call enable_raw_mode
lea rdi, [rel hide_cursor]
mov rsi, hide_cursor_len
call print_string
call init_gravity_timer
test rax,rax
js end
call initialize_board
call init_gravity_timer
call spawn_piece
call can_place_piece
call game_loop
lea rdi, [rel show_cursor]
mov rsi, show_cursor_len
call print_string
call disable_raw_mode
call clear_screen_window
;call render_grid
;call render_active_piece
;call initialize_board
;mov rdi,5
;mov rsi,3
;mov rdx,1
;call set_cell
;mov rdi, 5
;mov rsi, 4
;mov rdx, 1
;call set_cell
;mov rdi, 6
;mov rsi, 3
;mov rdx, 1
;call set_cell
;call render_grid
;mov rdi,rax
 ;mov rdi,5
 ;mov rsi, 10
 ;call set_cursor
 ;lea rdi, [rel upper_line]
 ;mov rsi,upper_line_len
 ;call print_string
 ;lea rdi, [rel message]
 ;mov rsi,message_len
 ;call print_string
 ;lea rdi, [rel lower_line]
 ;mov rsi , lower_line_len
 ;call print_string
jmp end

end:
 mov rax,60
 xor edi,edi
 syscall
