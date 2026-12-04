global _start

section .bss
 cursor_buffer resb 8
 board         resb 200
 input_buffer  resb 1
section .data
  upper_line db "====================",10
  upper_line_len equ $- upper_line
  message   db "     TETRIS         " ,10
  message_len equ $- message
  lower_line db"====================" ,10
  lower_line_len equ $- lower_line
  clear_screen db 27,"[2J"
  clear_screen_len equ $-clear_screen
  move_curser_to_top db 27,"[H"  
  move_curser_to_top_len equ $-move_curser_to_top
  dot db "   "
  dot_len equ $- dot
  block db "[] "
  block_len equ $- block
  new_line db 10
  new_line_len equ $- new_line
  border_char db "#"
  border_char_len equ $ - border_char
  top_bottom_wall db "################################",10
  top_bottom_len equ $ - top_bottom_wall
  current_piece dq T_piece
  current_row dq 5
  current_col dq 3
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

section .text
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
    cmp eax, 27
    jne .done
    call read_input
    cmp rax, 1
    jne .done
    movzx eax, byte [rel input_buffer]
    cmp eax, 91
    jne .done
    call read_input
    cmp rax, 1
    jne .done
    movzx eax, byte [rel input_buffer]
    cmp eax, 68
    je .left
    cmp eax, 67
    je .right
    cmp eax, 66
    je .down
    cmp eax, 65
    je .up
    jmp .done
.left:
    call move_left
    jmp .done
.right:
    call move_right
    jmp .done
.down:
    call move_down
    jmp .done
.up:
    ; Rot
    jmp .done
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
    imul rsi, 3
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
    lea rdi, [rel dot]
    mov rsi, dot_len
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


_start:
call initialize_board
call clear_screen_window
call render_grid
call render_active_piece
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
