TITLE Temperature Reading File Corrector     (Proj6_chrikris.asm)

; Author: Kristin Christensen
; Last Modified: 2025-06-05
; OSU email address: chrikris@oregonstate.edu
; Course number/section:   CS271 Section 401
; Project Number:  6               Due Date: 2025-06-08
; Description: This program takes a file of temperature readings represented by string-formatted integers
;	separated by a delimiter, and converts the integers to their numeric value representation. The program 
;	prompts a user for a filename, then opens and reads the file contents into memory. It parses the string
;	of ACSII characters, calculates the numeric value of each temperature reading, and stores those values 
;	in an array of signed integers. It then prints this resultant integer array to the screen in reverse order.

INCLUDE Irvine32.inc

; --------------------------------------------------------------
; Name: mGetString
;
; Prompts the user to enter a string and stores the input in
;	a byte-array.
;
; Preconditions: output array size is sufficient to capture user input
;
; Postconditions: EAX, ECX, EDX registers used
;
; Receives:
;	prompt		= prompt address
;	byteArray	= output array address
;	bytesRead	= output data variable
;	
; Returns:
;	byteArray	= a user-inputted string
;	bytesRead	= a count of characters read
;
; --------------------------------------------------------------
mGetString	MACRO	prompt:REQ, byteArray:REQ, bytesRead:REQ
	PUSH	EAX
	PUSH	ECX
	PUSH	EDX

; display a prompt for user input
	mDisplayString prompt

; get string from user (output, reference)
	MOV		EDX, OFFSET byteArray					; buffer address
	MOV		ECX, SIZEOF byteArray - 1				; specifies max characters to read
	CALL	ReadString

; store number of characters read
	MOV		bytesRead, EAX							; number of characters read
	
	POP		EDX
	POP		ECX
	POP		EAX
ENDM

; --------------------------------------------------------------
; Name: mDisplayString
;
; Prints a string to the screen.
;
; Preconditions: None
;
; Postconditions: EAX register used
;
; Receives:
;	arrayAddr	= the string address offset
;
; Returns: None
;
; --------------------------------------------------------------
mDisplayString	MACRO	strOffset:REQ
	PUSH	EDX
	; print the string at the memory address
	MOV		EDX, strOffset
	CALL	WriteString
	POP		EDX
ENDM

; --------------------------------------------------------------
; Name: mDisplayChar
;
; Prints a single ASCII character to the screen.
;
; Preconditions: charA is an immediate or constant
;
; Postconditions: EAX register used
;
; Receives:
;	charA	 = an ASCII-formatted character
;
; Returns: None
;
; --------------------------------------------------------------
mDisplayChar	MACRO	charA:REQ
	PUSH	EAX
	; print an ASCII-formatted character
	MOV		AL, charA
	CALL	WriteChar
	POP		EAX
ENDM

TEMPS_PER_DAY	= 24
DELIMITER		= ','
BUFFER_SIZE		= 200

.data
introMsg		BYTE	"Let's correct some errors! Provide me with a file of ASCII-formatted temperature",13,10,
						"values, and I'll reverse the ordering and print out the corrected temperatures.",13,10,13,10,0
userPrompt		BYTE	"Enter the name of the file to read: ",0
fileName		BYTE	21 DUP(0)								; entered by user
stringLength	DWORD	?										; number of characters in user-inputted string
fileHandle		DWORD	?
fileNameError	BYTE	"Invalid filename",13,10,0
fileReadError	BYTE	"Error: file did not read correctly",13,10,0
fileCloseError	BYTE	"Error: file did not close correctly", 13,10,0
bytesRead		DWORD	?										; number of characters read into fileBuffer array
fileBuffer		BYTE	BUFFER_SIZE DUP(0)						; memory buffer for input file read
tempArray		SDWORD	TEMPS_PER_DAY DUP(0)
displayMsg		BYTE	13,10,"Here are your temperature readings in the correct order:",13,10,0
farewellMsg		BYTE	13,10,13,10,"Thanks for using our service; I hope it has been helpful!",13,10,0

.code
main PROC
	
	; display a message introducing the program
	mDisplayString OFFSET introMsg
	
	; get a filename from the user
	mGetString OFFSET userPrompt, fileName, stringLength

	; open file and get file handle
	MOV		EDX, OFFSET fileName								; address of fileName to open
	CALL	OpenInputFile										
	MOV		fileHandle, EAX

	; check for file open errors
	CMP		EAX, INVALID_HANDLE_VALUE
	JNE		_validFileName										; file handle returned
	mDisplayString OFFSET fileNameError							; notify user of file open error
	CALL	CrLf
	JMP		_endProgram											; quit program
	
_validFileName:
	; read the input file into memory
	MOV		EAX, fileHandle
	MOV		EDX, OFFSET fileBuffer								; buffer address
	MOV		ECX, BUFFER_SIZE - 1									
	CALL	ReadFromFile										; EAX = number of bytes read from file
	MOV		bytesRead, EAX

	; check for file read errors
	JNC		_validRead											; file read executed correctly
	mDisplayString OFFSET fileReadError							; nofity user of file read error
	CALL	CrLf
	JMP		_endProgram											; quit program
	
_validRead:
	; close the input file
	MOV		EAX, fileHandle
	CALL	CloseFile

	; check for file close errors
	CMP		EAX, 0
	JNE		_validClose											; file closed correctly
	mDisplayString OFFSET fileCloseError						; notify user of file close error
	CALL	CrLf
	JMP		_endProgram											; quit program

_validClose:
	; print a display message for the user
	mDisplayString OFFSET displayMsg

	; parse and convert the first line of temperature readings
	PUSH	bytesRead											; number of characters read to fileBuffer
	PUSH	OFFSET fileBuffer
	PUSH	OFFSET tempArray
	CALL	ParseTempsFromString

	; print the temperature values in reverse order
	PUSH	OFFSET tempArray
	CALL	WriteTempsReverse

	; display a farewell message for the user
	mDisplayString OFFSET farewellMsg

_endProgram:

	Invoke ExitProcess,0	; exit to operating system
main ENDP

; --------------------------------------------------------------
; Name: ParseTempsFromString
;
; Converts a string of ASCII-formatted numbers to their numeric value
;	representation and stores the converted values in an array.
;
; Preconditions: destination array is type SDWORD, bytesRead contains
;	then count of characters read into the source array
;
; Postconditions: None
; 
; Receives:
;		[EBP+16]	= bytesRead
;		[EBP+12]	= OFFSET fileBuffer
;		[EBP+8]		= OFFSET tempArray
;
;		DELIMITER is a global constant
;
; Returns:
;		tempArray	= an SDWORD array of signed integer values
;
; --------------------------------------------------------------
ParseTempsFromString PROC
	LOCAL	accumValue:SDWORD, currDigit:SDWORD, negInt:BYTE
	PUSH	EAX												; save registers
	PUSH	EBX
	PUSH	ECX
	PUSH	EDX
	PUSH	ESI
	PUSH	EDI

	; initialize outer loop conditions
	MOV		ESI, [EBP+12]									; ESI = source array address
	MOV		EDI, [EBP+8]									; EDI = destination array address
	MOV		ECX, [EBP+16]									; ECX = loop counter
	DEC		ECX												; ignore null terminator
	MOV		accumValue, 0									; initialize local accumulator variable
	MOV		EBX, 10											; constant value used in conversion calculation
	CLD

	; load each character one-by-one from source array
_parseString:
	LODSB
	CMP		AL, 13											; check for carriage return char indicating end of line
	JE		_endProc
	CMP		AL, DELIMITER									; check for delimiter char
	JE		_storeInt
	CMP		AL, '-'											; check for ASCII minus char
	JNE		_processDigit
	MOV		negInt, 1										; local variable used to indicate a negative number
	LOOP	_parseString

_processDigit:
	; convert to numeric value and calculate accumulated integer value
	SUB		AL, 48											; convert char from ASCII to numeric value
	MOV		currDigit, EAX									; store the current digit in a local variable
	MOV		EAX, accumValue
	MUL		EBX
	ADD		EAX, currDigit									; multiply previous accumulated total by 10 and add current digit
	MOV		accumValue, EAX
	LOOP	_parseString

	; store converted signed integer in destination array
_storeInt:
	MOV		EAX, accumValue
	CMP		negInt, 1										; check local variable for negative number indicator
	JNE		_positiveInt
	NEG		EAX												; negate the value if integer should be negative
_positiveInt:
	STOSD													; store signed integer in destination array
	XOR		EAX, EAX										; clear register
	MOV		accumValue, 0									; reset local accumulator
	MOV		negInt, 0										; reset local negative integer indicator
	LOOP	_parseString

_endProc:
	POP		EDI												; restore registers
	POP		ESI
	POP		EDX
	POP		ECX
	POP		EBX
	POP		EAX
	RET		12
ParseTempsFromString ENDP

; --------------------------------------------------------------
; Name: WriteTempsReverse
;
; Prints an array of integers, separated by a delimiter, to the screen
;		in reverse order.
;
; Preconditions: source array contains TEMPS_PER_DAY number of signed integers
;
; Postconditions: None
; 
; Receives:
;		[EBP+8]	= OFFSET tempArray
;
;		DELIMITER, TEMPS_PER_DAY are global constants
;
; Returns: None
;
; --------------------------------------------------------------
WriteTempsReverse PROC
	PUSH	EBP
	MOV		EBP, ESP
	PUSH	EAX													; save registers
	PUSH	ECX
	PUSH	ESI

	; initialize loop conditions
	MOV		ECX, TEMPS_PER_DAY									; initialize loop counter
	MOV		ESI, [EBP+8]
	ADD		ESI, 4*TEMPS_PER_DAY
	SUB		ESI, 4												; ESI = address of last element in source array

	; print each temperature, separated by delimiter character, in reverse order
_printTemp:
	STD
	LODSD														; EAX = next element to print
	CALL	WriteInt											; print signed integer
	mDisplayChar DELIMITER										; print delimiter
	LOOP	_printTemp

	POP		ESI													; restore registers
	POP		ECX
	POP		EAX
	POP		EBP
	RET		4
WriteTempsReverse ENDP

END main
