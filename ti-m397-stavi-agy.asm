; ============================================================================
; ROM interfejsu Timex M397 (TOS) - modyfikacja STAVI (1991)
; dla ZX Spectrum 128K / 48K oraz Timex Computer 2048
; łączącego komputer ze stacją dysków FDD3 / FDD3000.
; ============================================================================
; Kompilacja: zasm -uw m397-stavi_komentarze.asm
;
; ZMIANY W WERSJI STAVI 128K WZGLĘDEM ORYGINALNEGO ROM M397:
; - Okablowanie portu #EF zmienione na BIT_SEND = 0x10 (zamiast 0x80).
; - Wektor resetu (#0000) zeruje port #FF i skacze do J0ff2 (#0FF2):
;   * wykrycie Timexa TC2048 (odczyt portu #FF == 0) i reset MMU (#F4 = 0),
;   * relokacja procedury RST128k pod #7FFD i wykrycie ZX Spectrum 128K
;     (po przełączeniu portu #7FFD na ROM 1 / 48K sprawdzenie bajtu #3880).
;   * na ZX Spectrum 128K przytrzymanie klawisza '0' przy resecie przełącza
;     na ROM 0 i uruchamia tryb 128K (skok do #00C7), w przeciwnym razie
;     włącza shadow ROM (RST 8 przy IY=0) i uruchamia TOS w trybie 48K.
; - Zmieniony komunikat powitalny: "© 91 STAVI 128K  TOS Vx.y".
;
; ARCHITEKTURA SPRZĘTOWA I STRONICOWANIE (SHADOW ROM):
; - Pamięć ROM ma rozmiar 4 KB (#0000-#0FFF) i jest odwzorowana w przestrzeni
;   adresowej dwukrotnie: #0000-#0FFF oraz #1000-#1FFF.
; - Shadow ROM załącza się automatycznie przy resecie (#0000) lub przy
;   pobraniu rozkazu spod adresu #0008 (RST 8 w BASIC-u lub celowe wywołanie
;   pod #0008 z rejestrem IY = 0).
; - Shadow ROM wyłącza się przez skok pod adres #0603 (EI; RET) lub #0604 (RET).
; - Komunikacja ze stacją FDD3000 odbywa się przez port #EF za pomocą
;   4-bitowego protokołu równoległego z dwoma liniami uzgadniania (bity 4 i 6).
;
; WYKORZYSTYWANE PROCEDURY GŁÓWNEGO ROM ZX SPECTRUM (przez cbas_i #031D):
;   #0010 PRINT_CHAR          #0D6E CLS_LOWER           #19E8 RECLAIM_2
;   #0020 GET_CHAR (COLLECT)  #1601 CHAN_OPEN           #1E94 FIND_INT1
;   #0030 ALLOC_BC_WORKSPACE  #1655 MAKE_ROOM           #1E99 FIND_INT2
;   #007B LD_A(HL)            #1664 POINTERS            #24FB SCANNING
;   #028E SCAN_KEYBOARD       #19E5 RECLAIM_1           #28B2 LOOK_VARS
;   #02BF KEYBOARD            #08CE MERGE               #2BF1 STK-FETCH
;
; MAPA DODATKOWEJ PAMIĘCI RAM INTERFEJSU (#2000-#23FF, 1 KB):
;   #2000-#20FF (bufdat)      : Bufor danych (256 bajtów)
;   #2100       (mod/command) : Numer operacji (komendy) TOS-u do wykonania
;   #2101-#210C               : Rejestry procesora przy przesyłaniu komend:
;                               #2101/#2102 AF, #2103/#2104 BC, #2105/#2106 DE,
;                               #2107/#2108 HL, #2109/#210A IX, #210B/#210C IY
;   #210D-#212C               : Tekst komunikatu błędu (32 bajty)
;   #212D       (header_len)  : Ilość bajtów nagłówka przy operacjach SAVE / LOAD
;   #212E       (chan/channel): Numer otwartego kanału
;   #212F-#2131 (typ)         : Nagłówek ramki przy komunikacji z FDD3000 (#EF):
;                               #212F rodzaj bloku (#C0-komenda, #D0-bufor danych)
;                               #2130 długość przesyłanego bloku (0 = 256 bajtów)
;                               #2131 znacznik poprawności ACK/NACK (#B0-OK, #E0-błąd)
;   #2132       (counter)     : Ilość prób przesłania bloku (maks. 10)
;   #2133       (file_type)   : Typ zapisywanego lub odczytywanego pliku (DATA, CODE itp.)
;   #2134-#2139               : Obszar zmiennych roboczych (różne funkcje zależnie
;                               od polecenia): #2134 (tmp_1), #2136 (tmp_2),
;                               #2138 (tmp_3), #2139 (tmp_4)
;   #213A       (system_flags): Znaczniki stanu systemu:
;                               bit 0 - system wykona rozkaz RET przy RST 8 (powrót z cbas_i)
;                               bit 1 - analizowane polecenie TOS jest poprawne
;                               bit 2 - trwa analiza składni / wyrażenia (SCANNING #24FB)
;                               bit 3 - podano długość lub numer rekordu
;                               bit 4 - trwa wyszukiwanie zmiennej (LOOK_VARS #28B2)
;                               bit 5 - trwa pobieranie liczb ze stosu (FIND_INT1/2)
;   #213B-#213C (fInit/error_proc) : Adres procedury obsługi błędu, gdy analizowany
;                               błąd nie jest rozkazem TOS-u (domyślnie #0082).
;                               Podając adres własnej procedury, można rozszerzyć
;                               listę rozkazów TOS-u.
;   #213D-#213E (return_proc) : Adres procedury powrotu do BASIC-u po wykonaniu
;                               rozkazu TOS-u (dom. #06E3, nie mylić z #0603).
;   #213F-#2140 (ch_add_tmp)  : Początkowa wartość CH_ADD podczas analizy składni (lub HL)
;   #2141-#2142 (cbas_de_tmp) : Chwilowe przechowanie DE podczas wywołania procedury CBAS
;   #2143-#2144               : Nieużywane
;   #2145-#2146 (prolen/rec_len)  : Długość odczytywanego lub zapisywanego bloku
;   #2147-#2148 (prostr/rec_addr) : Adres początkowy odczytywanego/zapisywanego bloku w RAM
;   #2149-#214A (txt_addr)    : Adres zmiennej tekstowej w obszarze VARS BASIC-u
;   #214B-#214C (rec_num)     : Długość lub numer rekordu
;   #214D       (filetyp/file_typ): Typ bloku przeznaczonego do zapisu/odczytu
;                                   (0=BASIC, 1=tablica num., 2=tablica znak., 3=CODE)
;   #214E-#214F (filelen/file_len): Długość tego bloku
;   #2150-#2151 (start/file_start): Adres początkowy bloku CODE / linia startowa
;   #2152-#2153               : Przy LOAD - długość programu w języku BASIC (VARS-PROG)
;   #2154-#23FF               : Pamięć wolna (684 bajty)
; ============================================================================
;
#target rom
#code ZX48_128,0,4096

; Stałe linii uzgadniania (handshake) portu #EF dla protokołu 4-bitowego.
; Istniały dwie wersje okablowania interfejsu: dla bitu nadawania 0x10 oraz 0x80.
; Wersja STAVI używa bitu 0x10 (linia D4).
BIT_SEND	equ	0x10		; Bit sygnalizujący gotowość/nadawanie (linia wyjściowa)

FLAG_SEND	equ	BIT_SEND	; Maska flagi nadawania (#10)
FLAG_LOW	equ	0x40		; Flaga odbioru / gotowości na młodszy półbajt (#40)
FLAG_HI		equ	(FLAG_SEND|FLAG_LOW) ; Obie linie aktywne (#50)
FLAG_MASK	equ	(FLAG_SEND|FLAG_LOW) ; Maska bitów sterujących portu #EF (#50)

; ----------------------------------------------------------------------------
; Wektor resetu (#0000): wyłącza przerwania, zeruje port #FF (tryb ekranu Timex)
; i przekazuje sterowanie do procedury wykrywania sprzętu w J0ff2 (#0FF2).
; ----------------------------------------------------------------------------
	di			; Zablokuj przerwania po resecie
	xor	a		; A = 0
	out	($FF),a		; Wyzeruj rejestr sterujący Timex (#FF: tryb 256x192, INT ON)
	jp	J0ff2		; Skocz do detekcji sprzętu (TC2048 vs ZX 48/128) w $0FF2
;
	ORG	$08
;
; ----------------------------------------------------------------------------
; J0008 (ti_on) - Główny punkt wejścia shadow ROM (#0008 / RST 8).
; Rozróżnia trzy przypadki wywołania:
;   1) IY == 0 : Celowe włączenie shadow ROM z kodu w RAM (np. callTI).
;                Natychmiast zdejmuje ramkę ze stosu i wraca do wywołującego.
;   2) IY != 0 i flaga powrotu w $213A : Powrót z procedury głównego ROM
;                ZX Spectrum wywołanej przez cbas_i (J031d) lub przerwanie jej
;                błędem RST 8 (obsługa w J0039).
;   3) IY != 0 bez flag : Przechwycony błąd BASIC (np. gwiazdka '*' po słowie
;                kluczowym) - przekazuje sterowanie do parsera komend TOS (J0039).
; ----------------------------------------------------------------------------
J0008:	di			; ti_on (J0008) - zablokuj przerwania przy wejściu do ROM
	push	hl		; Zachowaj HL i AF na stosie
	push	af		;
	push	iy		; Sprawdź czy IY == 0 (przez HL)
	pop	hl		;
	ld	a,h		;
	or	l		;
	jr	nz,J0039	; IY != 0 -> wejście przez RST 8 z BASIC-u lub powrót z CBAS
	pop	af		; IY == 0 -> tylko przełączono pamięć na shadow ROM
	pop	hl		; Odtwórz rejestry
	ret			; Wróć z włączonym shadow ROM
;
; ----------------------------------------------------------------------------
; J0015 (read_key) - Odczyt pojedynczego klawisza z klawiatury ZX Spectrum.
; Wykorzystuje procedurę KEYBOARD (#02BF) z głównego ROM przez cbas_i.
; Wyjście:
;   A = 0 (flaga Z)  - brak wciśniętego klawisza
;   A != 0 (flaga NZ)- kod ASCII klawisza zamieniony na wielką literę
; ----------------------------------------------------------------------------
J0015:	res	5,(iy+$01)	; read_key (J0015) - skasuj bit 5 FLAGS (brak nowego klawisza)
	set	3,(iy+$01)	; Ustaw bit 3 FLAGS (tryb K / standardowe dekodowanie)
	call	J031d		; cbas_i (J031d) - wywołaj procedurę z ROM Spectrum
	defw	$02bf		; KEYBOARD ($02bf) - skanowanie i dekodowanie klawiatury

	xor	a		; Domyślnie A = 0 (brak klawisza)
	bit	5,(iy+$01)	; Sprawdź bit 5 FLAGS (czy pojawił się nowy klawisz)
	ret	z		; Jeśli nie, zwróć A = 0, Z = 1
	ld	a,($5C08)	; LAST_K ($5C08) - pobierz kod ostatnio wciśniętego klawisza
	cp	$61		; Czy znak jest poniżej 'a' ($61)?
	ret	c		; Jeśli tak, zostaw bez zmian
	and	$DF		; Zamień małą literę ('a'..'z') na wielką ('A'..'Z')
	ret			;
;
; ----------------------------------------------------------------------------
; J0031 - Wydruk znaku nowej linii (CR, kod $0D) na bieżący strumień.
; ----------------------------------------------------------------------------
J0031:	ld	a,$0D		; Kod ENTER / nowej linii
	call	J031d		; cbas_i (J031d)
	defw	$0010		; PRINT_CHAR ($0010) - drukuj znak z A

	ret			;
;
; ----------------------------------------------------------------------------
; J0039 - Rozdzielacz wejść RST 8 oraz analizator nagłówka rozkazów TOS.
; Sprawdza flagi w $213A (system_flags):
;   - bit 2: trwało SCANNING ($24FB) -> skok do J022d
;   - bit 4: trwało LOOK-VARS ($28B2) -> skok do J064f
;   - bit 5: trwało FIND_INT1/2 ($1E94/$1E99) -> skok do J0255
;   - bit 0: normalny powrót z cbas_i -> kasuje bit 0, odtwarza HL i wraca
; Jeśli żadna flaga powrotu nie jest aktywna, sprawdza czy pod CH_ADD stoi
; znak '*' ($2A), a przed nim token słowa kluczowego (>= $A5). Jeśli tak,
; przeszukuje tablicę rozkazów D026b; w przeciwnym razie skacze do ($213B).
; ----------------------------------------------------------------------------
J0039:	pop	af		; Zdejmij zachowane AF (HL nadal na stosie)
	ld	hl,$213A	; system_flags ($213A)
	bit	2,(hl)		; Czy wywołano podczas SCANNING ($24FB)?
	jp	nz,J022d	; Tak -> obsługa powrotu / błędu ze SCANNING
	bit	4,(hl)		; Czy wywołano podczas LOOK-VARS ($28B2)?
	jp	nz,J064f	; Tak -> obsługa powrotu / błędu z LOOK-VARS
	bit	5,(hl)		; Czy wywołano podczas FIND_INT1/FIND_INT2?
	jp	nz,J0255	; Tak -> obsługa błędu przepełnienia liczby całkowitej
	bit	0,(hl)		; Czy to powrót z wywołania procedury ROM via cbas_i?
	res	0,(hl)		; Zawsze wyzeruj bit 0
	pop	hl		; Odtwórz HL sprzed RST 8
	ret	nz		; Jeśli bit 0 był ustawiony -> wróć za defw w cbas_i
	; --- Analiza potencjalnego rozkazu TOS (token + '*') ---
	ld	hl,($5C5D)	; CH_ADD ($5C5D) - aktualna pozycja w linii BASIC
	ld	($213F),hl	; ch_add_tmp ($213F) - zachowaj CH_ADD na wypadek błędu
	ld	a,(hl)		; Pobierz znak spod CH_ADD
	cp	$2A		; Czy to gwiazdka '*'?
	jr	nz,J007e	; Nie -> to zwykły błąd BASIC, nie rozkaz TOS
	dec	hl		; Cofnij wskaźnik na poprzedni bajt (słowo kluczowe)
	ld	a,(hl)		;
	cp	$A5		; Czy to token BASIC (>= $A5, tj. od RND wzwyż)?
	jr	c,J007e		; Nie -> to nie słowo kluczowe przed '*'
	ld	($5C5D),hl	; CH_ADD ($5C5D) - ustaw CH_ADD z powrotem na token
	ld	de,D026b	; DE = początek tablicy definicji rozkazów TOS
	ld	a,(hl)		;
	ld	b,a		; B = szukany token rozkazu
	ex	de,hl		; HL = wskaźnik w tablicy D026b, DE = CH_ADD
	ld	a,(hl)		; Pobierz pierwszy token z tablicy
J006d:	cp	b		; Czy pasuje do szukanego tokenu?
	jr	z,J008c		; Tak -> znaleziono definicję rozkazu!
J0070:	cp	$FE		; Przeskakuj deskryptor składni aż do znacznika $FE
	inc	hl		;
	ld	a,(hl)		;
	jr	nz,J0070	;
	inc	hl		; Pomiń 3 bajty za $FE (rozmiar ramki stosu + adres wykonania)
	inc	hl		;
	inc	hl		;
	ld	a,(hl)		; Pobierz token kolejnego wpisu
	cp	$FF		; Czy osiągnięto koniec tablicy ($FF)?
	jr	nz,J006d	; Nie -> sprawdzaj kolejny wpis
J007e:	ld	hl,($213B)	; error_proc ($213B) - domyślnie J0082 (lub własne rozszerzenie)
	jp	(hl)		; Przekaż obsługę błędu dalej
;
; ----------------------------------------------------------------------------
; J0082 - Domyślna procedura obsługi błędu nieznanego rozkazu (wskazywana przez
; $213B). Odtwarza CH_ADD z ch_add_tmp, wrzuca na stos adres $000B w głównym
; ROM (kontynuacja obsługi błędu RST 8 w Spectrum) i wyłącza shadow ROM.
; ----------------------------------------------------------------------------
J0082:	ld	hl,$000b	; Adres w ROM Spectrum zaraz za obsługą błędu
	push	hl		;
	ld	hl,($213F)	; ch_add_tmp ($213F) - przywróć wskaźnik na pierwotne miejsce
	jp	J0603		; ti_ret (J0603) - EI; RET (wyłącz shadow ROM)
;
; ----------------------------------------------------------------------------
; J008c - Interpreter deskryptora składni znalezionego rozkazu z tablicy D026b.
; Przeskakuje token i '*' w CH_ADD, pobiera następny znak przez GET_CHAR (#0020),
; a następnie wykonuje po kolei podprocedury parsujące z tablicy skoków D00c5
; aż do znacznika $FE. Po $FE wywołuje J033e (oczyszczenie stosu i test końca
; linii / trybu składni) i w trybie wykonania (RUN) skacze pod adres procedury
; wykonawczej z tablicy z adresem powrotu J06dc (interact_i -> powrót).
; ----------------------------------------------------------------------------
J008c:	inc	de		; Przesuń CH_ADD za token z powrotem na '*'
	ld	($5C5D),de	; CH_ADD ($5C5D)
	inc	hl		; Przesuń HL na pierwszy bajt deskryptora składni
	push	hl		;
	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020) - pomiń '*' i pobierz 1. znak
;
	pop	hl		; HL = wskaźnik w deskryptorze rozkazu
J0099:	ld	de,D00c5	; DE = baza tablicy adresów procedur parsujących
	ld	a,(hl)		; Pobierz kod elementu składni (parzysty indeks)
	cp	$FE		; Czy to koniec części składniowej ($FE)?
	jr	z,J00b8		; Tak -> przejdź do finalizacji i wykonania
	add	a,e		; Wylicz adres wpisu w D00c5: DE + A
	ld	e,a		;
	jr	nc,J00a6	;
	inc	d		;
J00a6:	push	hl		; Zachowaj bieżącą pozycję w deskryptorze
	ld	hl,J00b4	; Adres powrotu po wykonaniu procedury parsującej
	push	hl		;
	ex	de,hl		; Pobierz adres docelowy procedury z D00c5
	ld	e,(hl)		;
	inc	hl		;
	ld	d,(hl)		;
	push	de		; Wrzuć adres procedury na stos (wywołanie przez RET)
	ld	hl,($5C5D)	; HL = CH_ADD (przekazywane do procedury parsującej)
	ret			; Skocz do procedury parsującej
;
J00b4:	pop	hl		; Odtwórz wskaźnik w deskryptorze
	inc	hl		; Przejdź do kolejnego bajtu deskryptora
	jr	J0099		; Powtórz pętlę
;
J00b8:	call	J033e		; Zdejmij ramkę stosu ROM, sprawdź ':'/CR oraz tryb (SYNTAX/RUN)
	inc	hl		; W trybie RUN: pobierz z deskryptora 16-bitowy adres wykonania
	ld	e,(hl)		;
	inc	hl		;
	ld	d,(hl)		;
	ex	de,hl		; HL = adres procedury wykonawczej rozkazu
	ld	de,J06dc	; Adres powrotu: J06dc (interact_i -> return_proc)
	push	de		;
	jp	(hl)		; Uruchom procedurę wykonawczą rozkazu TOS
;
; ----------------------------------------------------------------------------
; D00c5 - Tablica skoków procedur parsujących używanych w deskryptorach D026b.
; Indeksowana parzystymi wartościami: $00, $02, ..., $20.
; ----------------------------------------------------------------------------
D00c5:	defw	J00ea		; $00: Wyrażenie liczbowe 8-bit -> tmp_1 ($2134)
	defw	J00fa		; $02: Wyrażenie tekstowe (string) -> stos kalkulatora
	defw	J0117		; $04: Pojedynczy znak z listy dozwolonej w deskryptorze -> tmp_2
	defw	J0149		; $06: Ustaw bit 1 system_flags (poprawne polecenie TOS)
	defw	J014f		; $08: Opcjonalnie '; liczba16' (długość rekordu) -> rec_num, bit 3
	defw	J0179		; $0A: Wymagane '; string [AT liczba16]' -> rec_num
	defw	J01b1		; $0C: Opcjonalna liczba 8-bit -> tmp_1 (domyślnie $80)
	defw	J01be		; $0E: Opcjonalny string lub opcja 'N' -> tmp_1
	defw	J01ca		; $10: Opcjonalna flaga 'N' przed końcem linii -> tmp_1 (0 lub 1)
	defw	J01fe		; $12: Opcjonalnie 'TO string' -> tmp_1 = $CC lub 0
	defw	J0217		; $14: Wymagany separator ';' ($3B)
	defw	J01ec		; $16: Opcjonalna flaga 'D' przed końcem linii -> tmp_1 (0 lub 1)
	defw	J01f3		; $18: Przenieś tmp_1 -> tmp_4 i sprawdź opcjonalne 'D'
	defw	J096d		; $1A: Parser składni dla rozkazu SAVE *
	defw	J0ba8		; $1C: Parser składni dla rozkazu LOAD *
	defw	J0872		; $1E: Parser i wykonanie rozkazu LIST *
	defw	J07a4		; $20: Parser i wykonanie rozkazu INPUT *
;
; ----------------------------------------------------------------------------
; J00e7 - Skok pomocniczy zgłaszający błąd składni ("C Nonsense in BASIC").
; ----------------------------------------------------------------------------
J00e7:	jp	J046a		; Błąd $0B
;
; ----------------------------------------------------------------------------
; J00ea (kod $00) - Parsuje obowiązkowe wyrażenie liczbowe i zapisuje wynik
; jako bajt 8-bitowy w tmp_1 ($2134).
; ----------------------------------------------------------------------------
J00ea:	call	J0223		; Wywołaj SCANNING ($24FB); Z=1 oznacza string, Z=0 liczbę
	jr	z,J00e7		; Jeśli string zamiast liczby -> błąd składni
	call	J0663		; Sprawdź tryb (bit 7 FLAGS)
	ret	z		; W trybie sprawdzania składni zakończ tutaj
	call	J0241		; W trybie RUN: pobierz liczbę 8-bit ze stosu (FIND_INT1)
	ld	($2134),a	; tmp_1 ($2134) - zapisz wynik
	ret			;
;
; ----------------------------------------------------------------------------
; J00fa (kod $02) - Parsuje obowiązkowe wyrażenie tekstowe (string).
; Po powrocie ze SCANNING cofa CH_ADD do znaku '$' lub '"' i wywołuje
; GET_CHAR (#0020), aby CH_ADD wskazywało na kolejny token po stringu.
; ----------------------------------------------------------------------------
J00fa:	call	J0223		; Wywołaj SCANNING ($24FB)
	jr	nz,J00e7	; Jeśli wynik nie jest stringiem -> błąd składni
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
J0102:	ld	a,(hl)		; Cofaj wskaźnik do '$' (koniec nazwy zmiennej) lub '"'
	cp	$24		; '$'
	jr	z,J010e		;
	cp	$22		; '"'
	jr	z,J010e		;
	dec	hl		;
	jr	J0102		;
;
J010e:	ld	($5C5D),hl	; CH_ADD ($5C5D)
	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020) - przejdź na znak po '$'/'\"'
;
	ret			;
;
; ----------------------------------------------------------------------------
; J0117 (kod $04) - Sprawdza czy bieżący znak (A) należy do listy dozwolonych
; znaków umieszczonej bezpośrednio po bajcie $04 w deskryptorze D026b
; i zakończonej bajtem $00.
; Małe litery zamienia na wielkie (odejmując $20 dla kodów >= $5B; uwaga: dla
; tokenu 'TO' ($CC) daje to $CC - $20 = $AC, co jest wykorzystywane w LET/MOVE).
; Wyjście: dopasowany znak trafia do tmp_2 ($2136), a wskaźnik deskryptora na
; stosie zostaje przesunięty za bajt $00 kończący listę.
; ----------------------------------------------------------------------------
J0117:	ld	a,(hl)		; Pobierz znak spod CH_ADD
	call	J0265		; Czy to koniec instrukcji (CR lub ':')?
	jr	z,J00e7		; Tak -> brak wymaganego znaku, błąd składni
	cp	$5B		; Znak poniżej '['?
	jr	c,J0123		; Tak -> nie konwertuj
	sub	$20		; Zamień małą literę na wielką (lub $CC -> $AC)
J0123:	ld	hl,$0000	; Odczytaj ze stosu zapisaną pozycję w deskryptorze
	add	hl,sp		; (na stosie: [ret J00b4, saved_HL w J00b4])
	inc	hl		;
	inc	hl		;
	ld	e,(hl)		; DE = adres bajtu $04 w deskryptorze
	inc	hl		;
	ld	d,(hl)		;
	inc	de		; DE = początek listy dozwolonych znaków
	ld	b,a		; B = badany znak
J012e:	ld	a,(de)		; Pobierz kolejny dozwolony znak z tablicy
	and	a		; Czy to terminator listy $00?
	jr	z,J00e7		; Tak -> znak niepasujący, błąd składni
	cp	b		; Czy pasuje?
	jr	z,J0138		; Tak -> zaakceptuj
	inc	de		;
	jr	J012e		;
;
J0138:	ld	($2136),a	; tmp_2 ($2136) - zapisz dopasowany znak/opcję
J013b:	inc	de		; Przesuń DE na koniec listy (do bajtu $00)
	ld	a,(de)		;
	and	a		;
	jr	nz,J013b	;
	ld	(hl),d		; Zaktualizuj wskaźnik deskryptora na stosie
	dec	hl		; (pętla J00b4 zrobi jeszcze inc hl za bajt $00)
	ld	(hl),e		;
	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020) - pobierz kolejny znak
;
	ret			;
;
; ----------------------------------------------------------------------------
; J0149 (kod $06) - Ustawia bit 1 system_flags ($213A), oznaczający że
; rozpoznane polecenie TOS jest składniowo poprawne.
; ----------------------------------------------------------------------------
J0149:	ld	hl,$213A	; system_flags ($213A)
	set	1,(hl)		; Polecenie poprawne
	ret			;
;
; ----------------------------------------------------------------------------
; J014f (kod $08) - Parsuje opcjonalny parametr długości rekordu po ';' (OPEN).
; Jeśli nie osiągnięto końca instrukcji: wymaga ';', pobiera 16-bitową liczbę
; do rec_num ($214B) i ustawia bit 3 w system_flags ($213A).
; Jeśli koniec instrukcji: zeruje bit 3 w system_flags ($213A).
; ----------------------------------------------------------------------------
J014f:	ld	a,(hl)		; Sprawdź znak pod CH_ADD
	call	J0265		; Koniec instrukcji (CR / ':')?
	jr	z,J0172		; Tak -> brak długości rekordu
	call	J0217		; Wymagaj ';'
	call	J0223		; Parsuj wyrażenie przez SCANNING
	jp	z,J046a		; Jeśli string zamiast liczby -> błąd składni
	call	J0663		; Tryb SYNTAX czy RUN?
	ret	z		; W trybie SYNTAX wróć
	call	J024b		; W trybie RUN: pobierz 16-bitową liczbę (FIND_INT2)
	ld	($214B),bc	; rec_num ($214B) - zapisz długość rekordu
	ld	a,($213A)	; system_flags ($213A)
	set	3,a		; Bit 3 = podano długość rekordu
J016e:	ld	($213A),a	; system_flags ($213A)
	ret			;
;
J0172:	ld	a,($213A)	; system_flags ($213A)
	res	3,a		; Brak długości rekordu
	jr	J016e		;
;
; ----------------------------------------------------------------------------
; J0179 (kod $0A) - Parsuje obowiązkowe '; wyrażenie_tekstowe' oraz opcjonalne
; 'AT numer_rekordu' (wykorzystywane przez PRINT * #n; expr$ [AT rec]).
; Wynik numeru rekordu trafia do rec_num ($214B) (0 gdy pominięto AT).
; ----------------------------------------------------------------------------
J0179:	call	J0217		; Wymagaj ';'
	call	J0223		; Wywołaj SCANNING dla wyrażenia tekstowego
	jp	nz,J046a	; Jeśli wynik liczbowy zamiast tekstu -> błąd składni
J0182:	ld	hl,($5C5D)	; CH_ADD ($5C5D) - punkt wejścia używany także przez INPUT *
	ld	a,(hl)		;
	call	J0265		; Koniec instrukcji?
	jr	z,J01aa		; Tak -> brak klauzuli AT, wyzeruj rec_num
	call	J0217		; Tu oczekuje ';' przed AT? Uwaga: J0217 sprawdza ';' ($3B)!
				; Jeśli brak ';' -> błąd. Po ';' spodziewa się tokenu AT ($AC)
	cp	$AC		; Czy kolejny znak to token AT ($AC)?
	jp	nz,J046a	; Nie -> błąd składni
	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020) - pobierz znak po AT
;
	call	J0223		; Parsuj wyrażenie liczbowe (numer rekordu)
	jp	z,J046a		; Jeśli string -> błąd składni
	call	J0663		; Tryb SYNTAX czy RUN?
	ret	z		;
	call	J024b		; Pobierz numer rekordu jako liczbę 16-bit (FIND_INT2)
	ld	($214B),bc	; rec_num ($214B)
	ret			;
;
J01aa:	ld	hl,$0000	; Brak klauzuli AT -> rec_num = 0
	ld	($214B),hl	; rec_num ($214B)
	ret			;
;
; ----------------------------------------------------------------------------
; J01b1 (kod $0C) - Parsuje opcjonalny parametr liczbowy 8-bit (np. numer
; kanału w CLOSE *). Gdy brak parametru, zapisuje $80 do tmp_1 ($2134).
; ----------------------------------------------------------------------------
J01b1:	ld	a,(hl)		;
	call	J0265		; Koniec instrukcji?
	jp	nz,J00ea	; Nie -> parsuj liczbę 8-bit do tmp_1
	ld	a,$80		; Brak parametru -> wartość domyślna $80
	ld	($2134),a	; tmp_1 ($2134)
	ret			;
;
; ----------------------------------------------------------------------------
; J01be (kod $0E) - Parsuje opcjonalny string oraz opcjonalny modyfikator 'N'.
; Jeśli podano string, ustawia tmp_1 = $80 i wywołuje J00fa.
; Jeśli nie podano stringu, przechodzi do J01ca (sprawdzenie 'N' lub końca).
; ----------------------------------------------------------------------------
J01be:	ld	a,(hl)		;
	call	J0265		; Koniec instrukcji?
	ld	a,$80		; Domyślnie tmp_1 = $80 (sygnalizuje obecność argumentu dla CAT/GOSUB)
	ld	($2134),a	; tmp_1 ($2134)
	jp	nz,J00fa	; Jeśli są znaki -> parsuj wyrażenie stringowe
;
; ----------------------------------------------------------------------------
; J01ca (kod $10) - Sprawdza opcjonalną flagę 'N' (np. SAVE * ... N = nadpisz
; bez pytania "Supersede?") przed końcem instrukcji (CR lub $1A).
; Wyjście: tmp_1 ($2134) = 1 jeśli podano 'N', lub 0 jeśli koniec linii.
; ----------------------------------------------------------------------------
J01ca:	ld	a,(hl)		; Pobierz znak spod CH_ADD
	and	$DF		; Zamień na wielką literę
	cp	$4E		; Czy to 'N'?
J01cf:	jr	z,J01e1		; Tak -> ustaw tmp_1 = 1 i przejdź do kolejnego znaku
	cp	$0D		; Czy to koniec linii CR ($0D)?
	jr	z,J01dc		; Tak -> ustaw tmp_1 = 0
	cp	$1A		; Czy to znak końca (lub ':' po and $DF: $3A & $DF = $1A!)
	jr	z,J01dc		; Tak! (dwukropek ':' $3A po AND $DF daje właśnie $1A!)
	jp	J046a		; Inny znak -> błąd składni
;
J01dc:	xor	a		; Brak flagi -> tmp_1 = 0
	ld	($2134),a	; tmp_1 ($2134)
	ret			;
;
J01e1:	ld	a,$01		; Podano flagę ('N' lub 'D') -> tmp_1 = 1
	ld	($2134),a	; tmp_1 ($2134)
	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020) - pobierz kolejny znak
;
	ret			;
;
; ----------------------------------------------------------------------------
; J01ec (kod $16) - Sprawdza opcjonalną flagę 'D' przed końcem instrukcji.
; Wykorzystuje wspólną logikę w J01cf (tmp_1 = 1 dla 'D', 0 dla CR / ':').
; ----------------------------------------------------------------------------
J01ec:	ld	a,(hl)		;
	and	$DF		; Na wielką literę
	cp	$44		; Czy to 'D'?
	jr	J01cf		; Wspólne rozgałęzienie z J01ca
;
; ----------------------------------------------------------------------------
; J01f3 (kod $18) - Przenosi tmp_1 ($2134) do tmp_4 ($2139), a jeśli tmp_1 != 0
; dodatkowo parsuje opcjonalną flagę 'D' do tmp_1 (FORMAT / GOSUB).
; ----------------------------------------------------------------------------
J01f3:	ld	a,($2134)	; tmp_1 ($2134)
	ld	($2139),a	; tmp_4 ($2139) - zapamiętaj flagę wcześniejszego parametru
	and	a		; Czy tmp_1 == 0?
	jr	nz,J01ec	; Jeśli != 0, sprawdź jeszcze opcjonalne 'D'
	jr	J01dc		; Jeśli 0, wyzeruj tmp_1 i wróć
;
; ----------------------------------------------------------------------------
; J01fe (kod $12) - Parsuje opcjonalną klauzulę 'TO string' (używane w FORMAT).
; Jeśli koniec instrukcji -> tmp_1 = 0.
; Jeśli nie koniec -> wymaga tokenu TO ($CC), wpisuje $CC do tmp_1 i parsuje string.
; ----------------------------------------------------------------------------
J01fe:	xor	a		; Domyślnie tmp_1 = 0
	ld	($2134),a	; tmp_1 ($2134)
	ld	a,(hl)		;
	call	J0265		; Koniec instrukcji?
	ret	z		; Tak -> brak TO
	cp	$CC		; Czy to token TO ($CC)?
	jp	nz,J046a	; Nie -> błąd składni
	ld	($2134),a	; tmp_1 ($2134) = $CC (sygnalizuje obecność drugiego stringu)
	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	jp	J00fa		; Parsuj drugi string
;
; ----------------------------------------------------------------------------
; J0217 - Wymaga znaku średnika ';' ($3B) pod CH_ADD; jeśli jest inny znak,
; zgłasza błąd składni (J046a). Po dopasowaniu pobiera kolejny znak (#0020).
; ----------------------------------------------------------------------------
J0217:	ld	a,(hl)		;
	cp	$3B		; Czy to ';'?
	jp	nz,J046a	; Nie -> błąd składni
	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	ret			;
;
; ----------------------------------------------------------------------------
; J0223 / J022d - Bezpieczne wywołanie ewaluatora wyrażeń SCANNING ($24FB)
; z głównego ROM ZX Spectrum.
; Ustawia bit 2 w system_flags ($213A), dzięki czemu zarówno normalny powrót
; ze SCANNING, jak i przerwanie błędem RST 8 w jego wnętrzu, trafiają do J022d.
; Wyjście z J022d:
;   - w razie błędu RST 8 wewnątrz SCANNING: skok do J0462 (przepisanie błędu ROM)
;   - po poprawnym wykonaniu: sprawdza bit 6 (iy+$01) -> Z=1 dla stringu, Z=0 dla liczby.
; ----------------------------------------------------------------------------
J0223:	ld	hl,$213A	; system_flags ($213A)
	set	2,(hl)		; Oznacz trwanie procedury SCANNING
	call	J031d		; cbas_i (J031d)
	defw	$24FB		; SCANNING ($24FB) - analiza wyrażenia BASIC
;
J022d:	res	2,(hl)		; Wyzeruj flagę SCANNING (bit 2) i powrotu CBAS (bit 0)
	res	0,(hl)		;
	pop	hl		; Zdejmij zapamiętane HL ze stosu (z J0008)
	pop	de		; Zdejmij adres powrotu / adres błędu ze stosu
	ld	hl,J022d	; Jeśli DE == J022d, SCANNING wróciło normalnie
	and	a		;
	sbc	hl,de		;
	jp	nz,J0462	; DE != J022d -> w SCANNING wystąpił RST 8 (DE = adres błędu)
	bit	6,(iy+$01)	; FLAGS bit 6: 0 = wartość tekstowa, 1 = wartość liczbowa
	ret			;
;
; ----------------------------------------------------------------------------
; J0241 / J024b / J0255 - Bezpieczne pobranie liczby całkowitej ze stosu
; kalkulatora ZX Spectrum:
;   J0241 -> FIND_INT1 ($1E94) -> 8-bitowy wynik w A
;   J024b -> FIND_INT2 ($1E99) -> 16-bitowy wynik w BC
; Ustawia bit 5 w system_flags ($213A). Jeśli procedura ROM zgłosi błąd
; przepełnienia ("Integer out of range", RST 8 pod $1E9F -> adres powrotu
; $1EA0), J0255 przechwytuje go i przekazuje kod błędu do J0462.
; ----------------------------------------------------------------------------
J0241:	ld	hl,$213A	; system_flags ($213A)
	set	5,(hl)		; Oznacz trwanie FIND_INT1/2
	call	J031d		; cbas_i (J031d)
	defw	$1E94		; FIND_INT1 ($1E94) - pobierz bajt ze stosu kalkulatora
;
J024b:	ld	hl,$213A	; system_flags ($213A)
	set	5,(hl)		; Oznacz trwanie FIND_INT1/2
	call	J031d		; cbas_i (J031d)
	defw	$1E99		; FIND_INT2 ($1E99) - pobierz słowo 16-bit ze stosu
;
J0255:	res	5,(hl)		; Skasuj bit 5 i bit 0 system_flags
	res	0,(hl)		;
	pop	hl		; Zdejmij HL z J0008
	pop	de		; Pobierz adres powrotu / błędu ze stosu
	ld	hl,$1EA0	; Adres tuż za instrukcją RST 8 w FIND_INT2 w ROM Spectrum
	and	a		;
	sbc	hl,de		; Czy błąd pochodzi z przepełnienia w FIND_INT1/2?
	ret	nz		; Nie -> normalny powrót (DE było równe J024b+... / J0255)
	jp	J0462		; Tak -> odczytaj kod błędu spod ($1EA0) i zgłoś błąd
;
; ----------------------------------------------------------------------------
; J0265 - Sprawdza czy znak w A oznacza koniec instrukcji BASIC:
;         CR ($0D) lub dwukropek ':' ($3A).
; Wyjście: flaga Z = 1 jeśli koniec instrukcji, Z = 0 w przeciwnym razie.
; ----------------------------------------------------------------------------
J0265:	cp	$0D		; ENTER / koniec linii ($0D)
	ret	z		;
	cp	$3A		; Separator instrukcji ':' ($3A)
	ret			;
;
; ----------------------------------------------------------------------------
; D026b - Tablica definicji wszystkich rozkazów TOS rozpoznawanych po '*'.
; Format pojedynczego wpisu:
;   1 bajt : Token słowa kluczowego ZX Spectrum BASIC (np. $CF = CAT)
;   N bajtów: Sekwencja parzystych indeksów procedur parsujących z tablicy D00c5
;             (indeks $04 ma bezpośrednio po sobie listę dozwolonych znaków
;              zakończoną bajtem $00)
;   1 bajt : $FE - znacznik końca deskryptora składni
;   1 bajt : Liczba bajtów ramek stosu ROM do usunięcia (przekazywana do J033e)
;   2 bajty: Adres procedury wykonawczej w shadow ROM (little-endian)
; Cała tablica kończy się bajtem $FF.
; UWAGA: Wpis dla NEXT ma w bajcie tokenu $FF zamiast $F3, przez co działa
; jak znacznik końca tablicy i instrukcja NEXT * jest nieosiągalna.
; ----------------------------------------------------------------------------
D026b:
	defb	$CF,$0E,$FE,$02,$17,$07							; CAT * ["maska"]
	defb	$EF,$1C,$06,$FE,$0A,$39,$0C						; LOAD * "nazwa" [...]
	defb	$F8,$1A,$06,$FE,$0A,$EE,$09						; SAVE * "nazwa" [...] [N]
	defb	$D3,$00,$14,$02,$14,$04,$49,$4F,$41,$52,$00,$08,$06,$FE,$0A,$E5,$08	; OPEN * nr;"nazwa";I|O|A|R[;rek]
	defb	$D4,$0C,$06,$FE,$0A,$D5,$08						; CLOSE * [nr]
	defb	$F5,$04,$23,$00,$00,$0A,$06,$FE,$0C,$48,$07				; PRINT * #nr;expr$ [;AT rec]
	defb	$EE,$04,$23,$00,$00,$14,$20,$FE,$00,$00,$00				; INPUT * #nr;var$ [;AT rec]
	defb	$F0,$1E,$FE,$00,$80,$08							; LIST * [#nr]
	defb	$E5,$04,$23,$00,$00,$06,$FE,$0C,$53,$08					; RESTORE * #nr
	defb	$D5,$02,$06,$FE,$0A,$A7,$0C						; MERGE * "nazwa"
	defb	$EC,$02,$16,$06,$FE,$0A,$44,$08						; GOTO * "komenda" [D]
	defb	$ED,$0E,$18,$06,$FE,$0A,$34,$08						; GOSUB * ["komenda"] [D]
	defb	$FC,$06,$FE,$0C,$4E,$08							; DRAW *
	defb	$D0,$02,$12,$18,$06,$FE,$0A,$9E,$0E					; FORMAT * "nazwa" [TO "cel"] [D]
	defb	$D2,$02,$10,$06,$FE,$0A,$BB,$08						; ERASE * "nazwa" [N]
	defb	$F1,$02,$04,$AC,$00,$02,$06,$FE,$08,$69,$09				; LET * "nowa" TO "stara" ($CC-$20=$AC)
	defb	$D1,$02,$04,$AC,$00,$02,$06,$FE,$0A,$2F,$09				; MOVE * "zrodlo" TO "cel" ($CC-$20=$AC)
	defb	$E9,$02,$06,$FE,$06,$C6,$08						; DIM * "nazwa"
	defb	$AB,$02,$04,$50,$55,$56,$49,$00,$06,$FE,$04,$BA,$0E			; ATTR * "nazwa" P|U|V|I
	defb	$FF,$0E,$06,$FE,$08,$5E,$08						; NEXT (błąd w oryginale: powinno być $F3 zamiast $FF)
	defb	$FF									; * EOT * (koniec tablicy)
;
; ----------------------------------------------------------------------------
; J031d (cbas_i) - Trampolina wywołująca procedurę z głównego ROM ZX Spectrum
; z wnętrza shadow ROM.
; Sposób wywołania:
;   call J031d
;   defw adres_w_ROM_Spectrum
; Działanie:
;   1. Zachowuje HL w ch_add_tmp ($213F) oraz DE w cbas_de_tmp ($2141).
;   2. Pobiera adres docelowy ze słowa umieszczonego bezpośrednio po 'call J031d'
;      i poprawia adres powrotu na stosie, aby wskazywał za 'defw'.
;   3. Ustawia bit 0 system_flags ($213A), po czym wrzuca na stos adres J0008
;      (jako powrót dla procedury Spectrum) oraz adres docelowy w ROM Spectrum.
;   4. Odtwarza HL i DE i skacze do J0603 (EI; RET), co wyłącza shadow ROM
;      i uruchamia procedurę ROM Spectrum. Gdy ta zrobi RET, wróci pod #0008,
;      ponownie włączając shadow ROM i wracając za 'defw'.
; ----------------------------------------------------------------------------
J031d:	ld	($213F),hl	; cbas_i (J031d) - zachowaj HL w ch_add_tmp ($213F)
	ld	($2141),de	; Zachowaj DE w cbas_de_tmp ($2141)
	pop	hl		; Pobierz adres wskazujący na słowo 'defw'
	ld	e,(hl)		; Odczytaj docelowy adres procedury ROM Spectrum do DE
	inc	hl		;
	ld	d,(hl)		;
	inc	hl		; Przesuń HL za 'defw' (właściwy adres powrotu)
	push	hl		; Odłóż poprawiony adres powrotu na stos
	ld	hl,$213A	; system_flags ($213A)
	set	0,(hl)		; Bit 0 = oczekiwany powrót przez #0008 z ROM Spectrum
	ld	hl,J0008	; ti_on (J0008) - po RET z ROM Spectrum przełączy na shadow ROM
	push	hl		;
	push	de		; Adres procedury w ROM Spectrum (zdjęty przez RET w J0603)
	ld	hl,($213F)	; Odtwórz oryginalne HL i DE dla wywoływanej procedury
	ld	de,($2141)	; cbas_de_tmp ($2141)
	jp	J0603		; ti_ret (J0603) - EI; RET -> wyłącz shadow ROM i skocz do (DE)
;
; ----------------------------------------------------------------------------
; J033e / J0347 - Oczyszczenie stosu z ramek głównego ROM oraz weryfikacja
; końca instrukcji i trybu wykonania (SYNTAX vs RUN).
; Wejście:
;   HL = wskaźnik na bajt $FE w deskryptorze D026b (J033e)
;        lub B = liczba bajtów do usunięcia ze stosu (J0347)
; Działanie:
;   - Zdejmuje z głębi stosu B bajtów (powstałych w ROM Spectrum przed RST 8).
;   - Sprawdza, czy pod CH_ADD znajduje się ':' lub CR (koniec instrukcji).
;   - Jeśli trwa tryb sprawdzania składni (FLAGS bit 7 == 0), zdejmuje adres
;     powrotu do J00b8 i wychodzi przez J0603 wprost do STMT-NEXT ($1BF4)
;     w ROM Spectrum.
;   - W trybie wykonania (RUN) wraca do J00b8.
; ----------------------------------------------------------------------------
J033e:	inc	hl		; Przejdź na bajt rozmiaru ramki stosu za $FE
	ld	($213F),hl	; ch_add_tmp ($213F) - zapamiętaj pozycję w deskryptorze
	ld	a,(hl)		; A = liczba bajtów do usunięcia ze stosu
	or	a		;
	jr	z,J034c		; Jeśli 0, nic nie zdejmuj
	ld	b,a		;
J0347:	pop	hl		; Zachowaj adres powrotu do wywołującego (J00b8)
J0348:	inc	sp		; Usuń B bajtów śmieci / ramek ze stosu
	djnz	J0348		;
	push	hl		; Odłóż adres powrotu z powrotem na stos
J034c:	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	a,(hl)		; Sprawdź znak na końcu polecenia
	call	J0265		; Czy to CR lub ':'?
	jp	nz,J046a	; Nie -> nadmiarowe znaki, błąd składni ($0B)
	ld	hl,($213F)	; Przywróć HL = wskaźnik w deskryptorze (dla J00b8)
	call	J0663		; Sprawdź bit 7 FLAGS (0=SYNTAX, 1=RUN)
	ret	nz		; W trybie RUN wróć do J00b8, by wykonać komendę
	ld	hl,$1BF4	; STMT-NEXT ($1BF4) - w trybie SYNTAX kontynuuj sprawdzanie linii
	ex	(sp),hl		; Podmień adres powrotu na STMT-NEXT
	jp	J0603		; ti_ret (J0603) - wyłącz shadow ROM i skocz do $1BF4
;
; ----------------------------------------------------------------------------
; J0364 (putcom_i) - Wysyła blok rozkazu (komendy) o długości 13 bajtów ($2100-$210C)
; do stacji FDD3000 przez port #EF.
; Wejście:
;   ($2100)        = kod komendy (ustawiony przez wywołującego)
;   AF, BC, DE, HL, IX, IY = parametry komendy (zapisywane do $2101-$210C)
; Wyjście:
;   Z = 1 jeśli wysłano poprawnie, w razie naciśnięcia BREAK błąd $14 -> J046c
; ----------------------------------------------------------------------------
J0364:	ld	($2103),bc	; putcom_i (J0364) - zapisz BC do reg_c ($2103)
	ld	($2105),de	; Zapisz DE do reg_de ($2105)
	ld	($2107),hl	; Zapisz HL do reg_hl ($2107)
	push	af		; Zapisz AF do reg_f/reg_a ($2101/$2102)
	pop	hl		;
	ld	($2101),hl	; reg_f ($2101)
	ld	($2109),ix	; Zapisz IX do reg_ix ($2109)
	ld	($210B),iy	; Zapisz IY do reg_iy ($210B)
J037c:	ld	a,$C0		; Typ bloku: $C0 = blok komendy/rejestrów
	ld	($212F),a	; block_type ($212F)
	ld	a,$0D		; Długość bloku: 13 bajtów ($2100-$210C)
	ld	($2130),a	; block_len ($2130)
J0386:	ld	hl,$2100	; command ($2100) - początek bufora komendy
	call	J0495		; putlock_i (J0495) - wyślij blok z kontrolą sumy i ACK
	ret	z		; Sukces (Z=1) -> powrót
	call	J0412		; Błąd transmisji -> sprawdź klawisz BREAK
	jr	c,J0386		; BREAK niewciśnięty -> ponawiaj próbę wysłania
	jp	J046c		; Wciśnięto BREAK -> zgłoś błąd $14 w BASIC-u
;
; ----------------------------------------------------------------------------
; J0395 (putdat_i) - Wysyła blok danych z bufora bufdat ($2000) do stacji FDD3000.
; Wejście:
;   A = liczba bajtów do wysłania (0 oznacza 256 bajtów)
; Wyjście:
;   Z = 1 po pomyślnym przesłaniu, w razie BREAK błąd $14 -> J046c
; ----------------------------------------------------------------------------
J0395:	ld	($2130),a	; putdat_i (J0395) - zapisz długość do block_len ($2130)
	ld	a,$D0		; Typ bloku: $D0 = blok danych
	ld	($212F),a	; block_type ($212F)
J039d:	ld	hl,$2000	; bufdat ($2000) - początek bufora danych
	call	J0495		; putlock_i (J0495) - wyślij blok
	ret	z		; Sukces (Z=1) -> powrót
	call	J0412		; Sprawdź klawisz BREAK
	jr	c,J039d		; BREAK niewciśnięty -> ponów transmisję
	jp	J046c		; Wciśnięto BREAK -> przerwij błędem $14
;
; ----------------------------------------------------------------------------
; J03ac (getheader_i) - Odbiera blok ze stacji FDD3000 (z ponowieniami do skutku
; lub do wciśnięcia BREAK) i sprawdza czy jest to blok komendy ($C0) czy danych ($D0).
; Wyjście:
;   Carry = 1 : odebrano blok komendy ($C0); rejestry AF, BC, DE, HL, IX
;               zostają odtworzone z $2101-$210A!
;   Carry = 0 : odebrano blok danych ($D0) w bufdat ($2000).
; ----------------------------------------------------------------------------
J03ac:	call	J04d6		; getheader_i (J03ac) -> getblock_i (J04d6)
	jr	z,J03b9		; Odebrano poprawnie (suma kontrolna OK)
	call	J0412		; Błąd transmisji -> sprawdź BREAK
	jr	c,J03ac		; Brak BREAK -> ponów odbiór
	jp	J046a		; BREAK -> przerwij błędem $0B (uwaga: skok do J046a zamiast J046c)
;
J03b9:	ld	a,($212F)	; block_type ($212F)
	cp	$C0		; Czy odebrano blok komendy/odpowiedzi ($C0)?
	jr	z,J03c2		; Tak -> odtwórz rejestry i ustaw Carry = 1
	and	a		; Blok danych ($D0) -> wyzeruj Carry (C = 0)
	ret			;
;
J03c2:	ld	hl,($2101)	; reg_f ($2101) - odtwórz rejestry przysłane przez FDD3000
	push	hl		;
	pop	af		;
	ld	bc,($2103)	; reg_c ($2103)
	ld	de,($2105)	; reg_de ($2105)
	ld	hl,($2107)	; reg_hl ($2107)
	ld	ix,($2109)	; reg_ix ($2109)
	scf			; Carry = 1 oznacza blok komendy ($C0)
	ret			;
;
; ----------------------------------------------------------------------------
; J03d8 (print_message) - Wypisuje na ekranie ciąg znaków zakończony bajtem $00.
; Wejście:
;   HL = adres tekstu. Sprytny trik z adresem:
;        - jeśli HL jest nieparzyste (np. $210D = error_message), drukuje maks. 32 znaki;
;        - jeśli HL jest parzyste (np. $2000 = bufdat), drukuje do 255 znaków do $00.
; Obsługuje też pauzowanie wydruku klawiszami: 'S' (Stop) zatrzymuje wypisywanie
; do momentu wciśnięcia klawisza 'Q' (Quit pause).
; ----------------------------------------------------------------------------
J03d8:	push	hl		; print_message (J03d8) - zachowaj adres tekstu
	ld	a,$FE		; Kanał -2 ('S' - górny ekran)
	call	J031d		; cbas_i (J031d)
	defw	$1601		; CHAN_OPEN ($1601)
;
	ld	a,$FF		; Wyłącz zatrzymywanie ekranu komunikatem "scroll?"
	ld	($5C8C),a	; SCR_CT ($5C8C)
	call	J0015		; read_key (J0015) - sprawdź czy wciśnięto 'S'
	cp	$53		; 'S'?
	jr	nz,J03f3	; Nie -> drukuj od razu
J03ec:	call	J0015		; Pauza: czekaj w pętli na klawisz 'Q'
	cp	$51		; 'Q'?
	jr	nz,J03ec	;
J03f3:	call	J0031		; Wydrukuj znak nowej linii (CR)
	pop	hl		; Odzyskaj adres tekstu
	push	hl		;
	ld	a,h		; Uwaga: tu testowany jest bit 0 rejestru L? Nie, H?!
				; Wait: L jest sprawdzane czy H? `ld a,h; rra` sprawdza bit 0 H!
				; Dla $210D H=$21 (bit 0 = 1 -> C=1 -> B=$00 -> limit 32 znaki);
				; dla $2000 H=$20 (bit 0 = 0 -> C=0 -> B=$21 -> pętla bez limitu 32 znaków!).
	rra			;
	ld	b,$00		; Dla H nieparzystego ($21xx): licznik B startuje od 0 (limit $21 = 32 znaki)
	jr	c,J0400		;
	ld	b,$21		; Dla H parzystego ($20xx): B=$21 (po inc b daje $22, omija cp $21 -> do 255 znaków)
J0400:	pop	hl		;
	inc	b		;
	ld	a,b		;
	cp	$21		; Czy osiągnięto limit 32 znaków (tylko gdy start od B=0)?
	ret	z		; Tak -> zakończ wydruk
	ld	a,(hl)		; Pobierz kolejny znak
	or	a		; Czy terminator $00?
	ret	z		; Tak -> koniec napisu
	inc	hl		;
	push	hl		;
	call	J031d		; cbas_i (J031d)
	defw	$0010		; PRINT_CHAR ($0010)
;
	jr	J0400		; Następny znak
;
; ----------------------------------------------------------------------------
; J0412 - Testuje jednoczesne wciśnięcie klawiszy BREAK (CAPS SHIFT + SPACE).
; Wyjście:
;   Carry = 1 : BREAK nie jest wciśnięty
;   Carry = 0, A = $14 : BREAK wciśnięty (kod błędu $14 = "L BREAK into program")
; ----------------------------------------------------------------------------
J0412:	ld	a,$7F		; Półwiersz B..SPACE (bit 0 = SPACE)
	in	a,($FE)		;
	rra			;
	ret	c		; SPACE puszczony -> brak BREAK (C=1)
	ld	a,$FE		; Półwiersz CAPS SHIFT..V (bit 0 = CAPS SHIFT)
	in	a,($FE)		;
	rra			;
	ret	c		; CAPS SHIFT puszczony -> brak BREAK (C=1)
	ld	a,$14		; Oba wciśnięte -> BREAK! (A = $14, C = 0)
	ret			;
;
; ----------------------------------------------------------------------------
; J0421 - Zapisuje kod statusu z A do reg_a ($2102) i dla wybranych błędów
; wewnętrznych TOS kopiuje czytelny komunikat tekstowy do error_message ($210D):
;   A = $81 -> "Supersede (Y/N) ? "
;   A = $4B -> "Wrong data type"
; ----------------------------------------------------------------------------
J0421:	ld	($2102),a	; reg_a ($2102)
	and	a		; Brak błędu (0)?
	ret	z		; Tak -> nic nie kopiuj
	cp	$81		; Czy kod pytania o nadpisanie ($81)?
	ld	de,D043F	; "Supersede (Y/N) ? "
	jr	z,J0433		;
	cp	$4B		; Czy kod niezgodnego typu pliku ($4B)?
	ld	de,D0452	; "Wrong data type"
	ret	nz		; Inny kod błędu (komunikat już przysłała stacja lub brak tekstu)
J0433:	push	hl		; Skopiuj 32 bajty komunikatu do $210D
	ld	hl,$210D	; error_message ($210D)
	ex	de,hl		;
	ld	bc,$0020	; 32 bajty
	ldir			;
	pop	hl		;
	ret			;
;
D043F:	defb	'Supersede (Y/N) ? '	; Komunikat pytania przed nadpisaniem pliku
	defb	$00			;
D0452:	defb	'Wrong data type'	; Komunikat niezgodnego typu danych przy LOAD
	defb	$00			;
;
; ----------------------------------------------------------------------------
; J0462 / J046a / J046c - Procedury zgłoszenia błędu do systemu ZX Spectrum.
;   J0462: Odczytuje kod błędu z głównego ROM Spectrum spod adresu DE (przez
;          LD_A(HL) #007B), używane po przechwyceniu RST 8 w SCANNING/LOOK_VARS.
;   J046a: Zgłasza błąd $0B ("C Nonsense in BASIC").
;   J046c: Ustawia SP na ERR_SP, zapisuje kod błędu A do ERR_NR (iy+0),
;          X_PTR na CH_ADD (miejsce błędu '?' w linii) i skacze do SET_STK (#16C5)
;          w głównym ROM z wyłączonym shadow ROM.
; ----------------------------------------------------------------------------
J0462:	ex	de,hl		; HL = adres bajtu kodu błędu w ROM Spectrum
	call	J031d		; cbas_i (J031d)
	defw	$007b		; LD_A(HL) ($007b) - pobierz kod błędu do A
;
	jr	J046c		;
;
J046a:	ld	a,$0B		; Kod $0B = "C Nonsense in BASIC"
J046c:	ld	sp,($5C3D)	; ERR_SP ($5C3D) - odtwórz stos obsługi błędów
	ld	(iy+$00),a	; ERR_NR ($5C3A) = kod błędu
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	($5C5F),hl	; X_PTR ($5C5F) - zaznacz pozycję błędu składni
	ld	hl,$16C5	; SET_STK ($16C5) - dalsza obsługa błędu w ROM Spectrum
	push	hl		;
	jp	J0603		; ti_ret (J0603) - wyłącz shadow ROM i przejdź do SET_STK
;
; ----------------------------------------------------------------------------
; J0480 / J048e - Pomyślny powrót z wykonania rozkazu TOS do BASIC-u.
; Ustawia ERR_NR = $FF (brak błędu), sprawdza bit 1 system_flags ($213A):
;   - jeśli 0: zwykły powrót przez J0603 (EI; RET)
;   - jeśli 1: skok do STMT-RET ($1B76) w głównym ROM (przejście do kolejnej instrukcji)
; ----------------------------------------------------------------------------
J0480:	ld	(iy+$00),$FF	; ERR_NR = $FF (OK)
	ld	hl,$213A	; system_flags ($213A)
	bit	1,(hl)		; Czy wykonano instrukcję TOS wymagającą STMT-RET?
	res	1,(hl)		; Wyzeruj flagę
	jp	z,J0603		; Nie -> po prostu wyłącz shadow ROM i wróć
J048e:	ld	hl,$1B76	; STMT-RET ($1B76) w ROM Spectrum
	push	hl		;
	jp	J0603		; ti_ret (J0603) - wyłącz shadow ROM i kontynuuj BASIC
;
; ----------------------------------------------------------------------------
; J0495 (putlock_i) - Wysyła cały blok (nagłówek 3B + dane + suma kontrolna 1B)
; przez port #EF i odbiera bajt potwierdzenia ($B0 = OK). Ponawia do 10 razy.
; Wejście:
;   HL = adres bufora danych ($2100 lub $2000)
;   ($212F) = typ bloku ($C0 lub $D0), ($2130) = długość (0 = 256 bajtów)
; Wyjście:
;   Z = 1, A = 0 : transmisja potwierdzona ($B0)
;   Z = 0, A = 3 : przekroczono limit 10 prób lub błąd/timeout transmisji
; ----------------------------------------------------------------------------
J0495:	push	de		; putlock_i (J0495)
	push	bc		;
	push	hl		;
	ld	a,$0A		; Licznik prób = 10
	ld	($2132),a	; counter ($2132)
J049d:	ld	hl,$212F	; block_type ($212F) - wyślij 3 bajty nagłówka ramki
	ld	b,$03		;
	ld	c,$00		; C = akumulator sumy kontrolnej
	call	J052e		; Wyślij nagłówek (3 bajty)
	ld	a,($2130)	; block_len ($2130)
	ld	b,a		; Liczba bajtów danych (0 oznacza 256 bajtów w djnz!)
	pop	hl		; Odzyskaj adres bufora (pozostawiając na stosie do ew. powtórki)
	push	hl		;
	call	J052e		; Wyślij dane bloku, sumując bajty w C
	ld	a,c		; Wylicz sumę kontrolną: -C (dopełnienie do 256)
	neg			;
	call	J052a		; Wyślij 1 bajt sumy kontrolnej
	ld	hl,$2131	; block_flag ($2131) - odbierz 1 bajt potwierdzenia ze stacji
	call	J0581		;
	ld	a,($2131)	; block_flag ($2131)
	cp	$B0		; Czy stacja odesłała $B0 (OK)?
	jr	nz,J04c8	; Nie -> spróbuj ponownie
	xor	a		; Tak -> Z = 1, A = 0
J04c4:	pop	hl		;
	pop	bc		;
	pop	de		;
	ret			;
;
J04c8:	ld	a,($2132)	; counter ($2132) - zmniejsz licznik prób
	dec	a		;
	ld	($2132),a	; counter ($2132)
	jr	nz,J049d	; Jeśli próby > 0 -> wyślij blok ponownie
J04d1:	ld	a,$03		; Wyjście z błędem transmisji (A = 3, Z = 0)
	and	a		;
	jr	J04c4		;
;
; ----------------------------------------------------------------------------
; J04d6 (getblock_i) - Odbiera cały blok ze stacji FDD3000 przez port #EF:
; czeka na nagłówek ($C0 lub $D0), odbiera dane do $2100 lub $2000 oraz
; bajt sumy kontrolnej. Jeśli suma wszystkich bajtów mod 256 == 0, odsyła $B0 (OK);
; w przeciwnym razie odsyła $E0 (NACK) i ponawia do 10 razy.
; Wyjście:
;   Z = 1 : odebrano poprawnie (A = $B0)
;   Z = 0, A = 4 : błąd sumy po 10 próbach (lub A = 3 przy timeout)
; ----------------------------------------------------------------------------
J04d6:	push	de		; getblock_i (J04d6)
	push	bc		;
	push	hl		;
	ld	a,$0A		; Licznik prób = 10
	ld	($2132),a	; counter ($2132)
J04de:	ld	hl,$212F	; block_type ($212F) - odbierz 3 bajty nagłówka ramki
	ld	b,$03		;
	ld	c,$00		; C = suma kontrolna
	call	J0583		; Odbierz 3 bajty nagłówka
	ld	a,($212F)	; block_type ($212F)
	cp	$C0		; Czy to blok komendy ($C0)?
	jr	z,J04f5		;
	cp	$D0		; Czy to blok danych ($D0)?
	jr	z,J04fa		;
	jr	J04de		; Nieznany typ nagłówka -> czekaj na poprawny nagłówek
;
J04f5:	ld	hl,$2100	; command ($2100) - docelowy bufor dla bloku $C0
	jr	J04fd		;
;
J04fa:	ld	hl,$2000	; bufdat ($2000) - docelowy bufor dla bloku $D0
J04fd:	ld	a,($2130)	; block_len ($2130) - długość bloku
	ld	b,a		;
	call	J0583		; Odbierz B bajtów danych
	ld	hl,$2131	; block_flag ($2131) - odbierz 1 bajt sumy kontrolnej
	call	J0581		;
	ld	a,c		; Całkowita suma (nagłówek + dane + suma) powinna dać 0
	and	a		;
	jr	z,J0523		; Suma == 0 -> blok poprawny, wyślij $B0
	ld	a,($2132)	; counter ($2132) - błąd sumy kontrolnej
	dec	a		;
	ld	($2132),a	; counter ($2132)
	jr	z,J051e		; Wyczerpano 10 prób -> błąd A = 4
	ld	a,$E0		; Wyślij NACK ($E0) i poproś o retransmisję
	call	J052a		;
	jr	J04de		;
;
J051e:	ld	a,$04		; A = 4, Z = 0 (przekroczono limit błędów sumy)
	and	a		;
	jr	J04c4		;
;
J0523:	ld	a,$B0		; Wyślij ACK ($B0) i wróć z flagą Z = 1
	call	J052a		;
	jr	J04c4		; (uwaga: xor a nie jest tu potrzebne, bo J052a kończy się xor a -> Z=1!)
;
; ----------------------------------------------------------------------------
; J052a / J052e - Niskopoziomowe nadawanie bajtów przez port #EF (protokół 4-bitowy).
;   J052a: Wysyła pojedynczy bajt z rejestru A.
;   J052e: Wysyła B bajtów począwszy od adresu HL, dodając je do sumy kontrolnej C.
; Protokół wysłania 1 bajtu (młodszy półbajt E, potem starszy półbajt D):
;   1. Wystawia na #EF młodszy półbajt (bez flag), czeka aż stacja wystawi FLAG_LOW ($40).
;   2. Wystawia młodszy półbajt | FLAG_SEND ($10), czeka na potwierdzenie FLAG_HI ($50).
;   3. Wystawia starszy półbajt | FLAG_SEND, po czym zdejmuje FLAG_SEND (zostawia sam
;      starszy półbajt) i czeka aż stacja wyzeruje obie flagi (stan $00).
; Timeout którejkolwiek pętli (256 odczytów) zdejmuje stan portu i wraca błędem w J04d1.
; ----------------------------------------------------------------------------
J052a:	ld	b,$01		; Wyślij 1 bajt z A
	jr	J052f		;
;
J052e:	ld	a,(hl)		; Pobierz kolejny bajt z (HL)
J052f:	ld	d,a		;
	add	a,c		; Dodaj bajt do sumy kontrolnej C
	ld	c,a		;
	push	bc		; Zachowaj licznik B i sumę C
	ld	a,d		;
	and	$0F		; Wyodrębnij młodszy półbajt (bity 0-3)
	out	($EF),a		; Wystaw go na port #EF (bity handshake = 0)
	ld	e,a		; E = młodszy półbajt
	ld	a,d		; Wyodrębnij starszy półbajt i przesuń na bity 0-3
	and	$F0		;
	rrca			;
	rrca			;
	rrca			;
	rrca			;
	ld	d,a		; D = starszy półbajt (na bitach 0-3)
	ld	bc,FLAG_MASK	; B = 0 (256 iteracji timeout), C = FLAG_MASK ($50)
J0544:	in	a,($EF)		; Czekaj aż stacja zasygnalizuje gotowość (FLAG_LOW = $40)
	and	c		;
	cp	FLAG_LOW	;
	jr	z,J054f		;
	djnz	J0544		;
	jr	J0572		; Timeout!
;
J054f:	ld	a,e		; Wystaw młodszy półbajt z flagą FLAG_SEND ($10)
	or	FLAG_SEND	;
	out	($EF),a		;
	ld	b,$00		; Timeout = 256 iteracji
J0556:	in	a,($EF)		; Czekaj na odpowiedź stacji FLAG_HI ($50)
	and	c		;
	cp	FLAG_HI		;
	jr	z,J0561		;
	djnz	J0556		;
	jr	J0572		; Timeout!
;
J0561:	ld	a,d		; Wystaw starszy półbajt z FLAG_SEND, a następnie zdejmij FLAG_SEND
	or	FLAG_SEND	;
	out	($EF),a		;
	ld	a,d		;
	out	($EF),a		;
	ld	b,$00		; Timeout = 256 iteracji
J056b:	in	a,($EF)		; Czekaj aż obie linie uzgadniania opadną do 0
	and	c		;
	jr	z,J057b		; Odebrano oba półbajty -> sukces dla tego bajtu
	djnz	J056b		;
J0572:	ld	a,$00		; Timeout transmisji: wyzeruj port #EF, oczyść stos i wyjdź błędem (J04d1)
	out	($EF),a		;
	pop	bc		;
	pop	hl		;
	jp	J04d1		;
;
J057b:	pop	bc		; Odzyskaj B (licznik bajtów) i C (sumę kontrolną)
	inc	hl		; Następny bajt bufora
	djnz	J052e		;
	xor	a		; Z = 1, A = 0
	ret			;
;
; ----------------------------------------------------------------------------
; J0581 / J0583 - Niskopoziomowy odbiór bajtów z portu #EF (protokół 4-bitowy).
;   J0581: Odbiera 1 bajt pod adres HL.
;   J0583: Odbiera B bajtów pod adres HL, dodając je do sumy kontrolnej C.
; Protokół odbioru 1 bajtu:
;   1. Wystawia FLAG_LOW ($40), czeka aż stacja wystawi FLAG_SEND ($10) i czyta
;      młodszy półbajt do E.
;   2. Wystawia FLAG_HI ($50), czeka aż stacja wyzeruje FLAG_SEND (stan $00)
;      i czyta starszy półbajt do D.
;   3. Zeruje flagi na porcie #EF, składa bajt (D<<4 | E), zapisuje do (HL).
; ----------------------------------------------------------------------------
J0581:	ld	b,$01		; Odbierz 1 bajt pod (HL)
J0583:	push	bc		; Zachowaj B i C
	ld	a,FLAG_LOW	; Zgłoś gotowość do odbioru młodszego półbajtu (FLAG_LOW = $40)
	out	($EF),a		;
	ld	bc,FLAG_MASK	; B = 0 (256 prób), C = FLAG_MASK ($50)
J058b:	in	a,($EF)		; Odczytaj port #EF
	ld	e,a		; E = odczyt z młodszym półbajtem na bitach 0-3
	and	c		;
	cp	FLAG_SEND	; Czy stacja wystawiła FLAG_SEND ($10)?
	jr	z,J0597		;
	djnz	J058b		;
	jr	J0572		; Timeout!
;
J0597:	ld	a,FLAG_HI	; Potwierdź odbiór 1. półbajtu wystawiając FLAG_HI ($50)
	out	($EF),a		;
	ld	b,$00		;
J059d:	in	a,($EF)		; Odczytaj port #EF
	ld	d,a		; D = odczyt ze starszym półbajtem na bitach 0-3
	and	c		;
	jr	z,J05a7		; Czy stacja zdjęła FLAG_SEND (bity handshake == 0)?
	djnz	J059d		;
	jr	J0572		; Timeout!
;
J05a7:	out	($EF),a		; A ma wyzerowane bity handshake (4 i 6) -> wyzeruj linie na #EF
	ld	a,e		; Młodszy półbajt
	and	$0F		;
	ld	e,a		;
	ld	a,d		; Starszy półbajt przesuń na bity 4-7
	and	$0F		;
	rlca			;
	rlca			;
	rlca			;
	rlca			;
	or	e		; Złóż cały bajt
	ld	(hl),a		; Zapisz do bufora
	pop	bc		; Odzyskaj B i C
	add	a,c		; Dodaj odebrany bajt do sumy kontrolnej C
	ld	c,a		;
	inc	hl		;
	djnz	J0583		; Odbierz kolejny bajt
	xor	a		; Z = 1, A = 0
	ret			;
;
; ----------------------------------------------------------------------------
; D05be - Nazwa programu autostartu wczytywanego automatycznie przy resecie.
; ----------------------------------------------------------------------------
D05be:	defb	'START'		
	defb	$00		
;
; ----------------------------------------------------------------------------
; J05cd / RST128k ($05CD-$05FF) - Rozszerzenie STAVI dla ZX Spectrum 128K.
; Wykorzystuje wolny obszar pamięci ROM między D05be ($05BE-$05C3) a $0603.
;
; Wejście (z J0ff9): HL = $7FFC, SP = $7FFC.
; Działanie J05cd:
;   1. Zwiększa HL do $7FFD (adres docelowy w RAM oraz adres portu stronicowania 128K).
;   2. Odkłada $7FFD dwukrotnie na stos: raz jako adres powrotu dla RET (skok do RAM),
;      a drugi raz dla instrukcji POP BC w procedurze RST128k (BC = $7FFD).
;   3. Kopiuje blok RST128k ($0026 = 38 bajtów) pod adres $7FFD w RAM i wykonuje RET.
; ----------------------------------------------------------------------------
	ORG	$05CD
;
J05cd:	inc	l		; HL = $7FFD (zarówno cel relokacji w RAM, jak i port 128K)
	push	hl		; Odłóż $7FFD na stos (dla POP BC wewnątrz RST128k)
	push	hl		; Odłóż $7FFD na stos (jako adres skoku przy RET)
	ex	de,hl		; DE = $7FFD (adres docelowy kopiowania)
	ld	hl,RST128k	; HL = adres źródłowy bloku w ROM ($05DA)
	ld	bc,$0026	; Długość procedury RST128k (38 bajtów)
	ldir			; Skopiuj RST128k pod $7FFD (po ldir: BC = $0000)
	ret			; Skocz do skopiowanej procedury pod $7FFD w RAM

; ----------------------------------------------------------------------------
; RST128k (kompilowane pod adres docelowy $7FFD dyrektywą .phase).
; Dyrektywa .phase <adres> asemblera Zasm powoduje, że dalszy kod jest
; kompilowany pod podany adres docelowy (etykiety i skoki liczone od $7FFD),
; lecz w pliku wynikowym ROM pozostaje bezpośrednio za J05cd ($05DA-$05FF).
; .dephase wyłącza tę funkcjonalność.
;
; Działanie po uruchomieniu pod $7FFD (przy włączonym shadow ROM):
;   1. Ustawia IY = $0000 (z BC == 0 po LDIR), aby późniejszy RST 8 ponownie
;      włączył shadow ROM bez wywołania parsera BASIC.
;   2. Wykonuje pętlę opóźniającą (~65 tys. obiegów) na stabilizację sprzętu.
;   3. Zdejmuje $7FFD do BC, zapisuje $10 na port $7FFD (wybór ROM 1 = 48K BASIC
;      w ZX Spectrum 128K, RAM bank 0) i wyłącza shadow ROM przez CALL $0604.
;   4. Bada bajt pod $3880 w głównym ROM Spectrum:
;      - w ZX Spectrum 48K / Timex TC2048 obszar $386E-$3CFF zawiera $FF
;        (inc a -> Z=1 -> skok do J05ef, czyli uruchomienie TOS-u),
;      - w ZX Spectrum 128K (ROM 1) pod $3880 znajdują się łatki 128K (!= $FF).
;   5. Na ZX 128K (J05f3) sprawdza klawisz '0' (port $EFFE, bit 0):
;      - klawisz '0' NIE wciśnięty (Carry = 1) -> J05ef: RST 8 włącza shadow ROM
;        i skacze do J0ee1 (start TOS w trybie 48K),
;      - klawisz '0' wciśnięty (Carry = 0) -> przełącza port $7FFD na $00
;        (ROM 0 = edytor 128K) i skacze do $00C7 (ROM128_RST0), pomijając
;        wektory $0000/$0008, aby nie załączyć ponownie shadow ROM.
; ----------------------------------------------------------------------------
RST128k:
	.phase $7ffd

	push	bc		; BC = $0000 (wartość po LDIR)
	pop	iy		; IY = $0000 (znacznik dla J0008 przy późniejszym RST 8)
J05dd:	dec	bc		; Pętla opóźniająca (~65536 iteracji)
	inc	b		;
	djnz	J05dd		;
	pop	bc		; BC = $7FFD (adres portu stronicowania ZX Spectrum 128K)
	ld	a,$10		; Bit 4 = 1 -> wybierz ROM 1 (48K BASIC) w ZX Spectrum 128K
	out	(c),a		; Zapisz do portu $7FFD (na 48K/TC2048 ignorowane)
	call	J0604		; ti_ret_noei (J0604) - wyłącz shadow ROM (zwraca do RAM $800C)
	ld	a,($3880)	; Odczytaj bajt $3880 z aktualnie widocznego głównego ROM
	inc	a		; Czy pod $3880 jest $FF (klasyczny ROM 48K / TC2048)?
	jr	nz,J05f3	; Nie -> wykryto ROM 1 ZX Spectrum 128K, sprawdź klawisz '0'
J05ef:	rst	8		; Przy IY=0 wywołanie #0008 tylko włącza shadow ROM i wraca
	jp	J0ee1		; Uruchom właściwą procedurę startową TOS-u
;
J05f3:	ld	a,$EF		; Półwiersz klawiatury 0, 9, 8, 7, 6 (port $EFFE)
	in	a,($FE)		;
	rra			; Bit 0 (klawisz '0') do flagi Carry (0 = wciśnięty)
	jr	c,J05ef		; Klawisz '0' nie wciśnięty -> uruchom TOS (J05ef)
	xor	a		; Klawisz '0' wciśnięty -> A = $00 (ROM 0: tryb 128K)
	out	(c),a		; Przełącz port $7FFD na ROM 0 (128K Editor/Menu)
	jp	$00c7		; ROM128_RST0 ($00c7) - uruchom tryb 128K bez wywołania $0000

	.dephase

; ############ DO NOT CHANGE! ############
; Stałe adresy wyjściowe i publiczna tablica skoków (API) shadow ROM TOS.
; Skok pod $0603 lub $0604 wyłącza sprzętowo shadow ROM i wraca do ROM/RAM Spectrum.
	ORG	$0603
;
J0603:	ei			; ti_ret (J0603) - włącz przerwania i wyłącz shadow ROM
J0604:	ret			; ti_ret_noei (J0604) - wyłącz shadow ROM bez EI

; >>>>>>>>>>>>   TABLICA SKOKÓW (API TOS pod #0605)   <<<<<<<<<<<<
J0605:	jp	J0395		; #0605 putdat_i   : Wyślij blok danych z bufdat ($2000), dł. w A
	jp	J0364		; #0608 putcom_i   : Wyślij komendę ($2100-$210C), rejestry = parametry
	jp	J03ac		; #060B getheader_i: Odbierz blok komendy ($C0 -> C=1) lub danych ($D0 -> C=0)
	jp	J0495		; #060E putlock_i  : Wyślij ramkę z bufora HL z potwierdzeniem ACK
	jp	J04d6		; #0611 getblock_i : Odbierz ramkę do $2100/$2000 z weryfikacją sumy
	jp	J0d94		; #0614 getrec_i   : Odczytaj rekord z otwartego kanału ($212E)
	jp	J0dbf		; #0617 rdmem_i    : Odczytaj blok prolen ($2145) bajtów do prostr ($2147)
	jp	J0b54		; #061A wrmem_i    : Zapisz blok prolen ($2145) bajtów spod prostr ($2147)
	jp	J031d		; #061D cbas_i     : Wywołaj procedurę głównego ROM Spectrum (defw addr)
	jp	J0a61		; #0620 savep_i    : Zapisz plik na dysk (nagłówek + dane)
	jp	J0cc1		; #0623 loadp_i    : Wczytaj plik z dysku (nagłówek + dane)
	jp	J0688		; #0626 interact_i : Pętla obsługi komunikatów / dialogu ze stacją
; ############ ############## ############
;
; ----------------------------------------------------------------------------
; J0629 / J0632 - Zwalnia istniejącą zmienną tekstową lub tablicową w obszarze
; VARS BASIC-u za pomocą procedury RECLAIM_2 ($19E8) z ROM Spectrum.
; J0629 sprawdza najpierw bit 7 tmp_2 ($2136) - jeśli 1, zmienna nie istniała
; wcześniej, więc nie ma czego zwalniać.
; J0632 przyjmuje adres zmiennej w HL (przed nią jest bajt nazwy i 2B długości).
; ----------------------------------------------------------------------------
J0629:	ld	a,($2136)	; tmp_2 ($2136)
	bit	7,a		; Bit 7 = 1 oznacza nowo tworzoną zmienną (brak starej)
	ret	nz		;
	ld	hl,($2149)	; txt_addr ($2149) - adres istniejącej zmiennej
J0632:	call	J0663		; W trybie SYNTAX nic nie modyfikuj w pamięci
	ret	z		;
	push	hl		; Odczytaj 16-bitową długość zmiennej (offset +1, +2)
	inc	hl		;
	ld	c,(hl)		;
	inc	hl		;
	ld	b,(hl)		;
	inc	bc		; Dodaj 3 bajty na nagłówek zmiennej (nazwa + 2B długości)
	inc	bc		;
	inc	bc		;
	pop	hl		; HL = początek zmiennej w VARS
	call	J031d		; cbas_i (J031d)
	defw	$19E8		; RECLAIM_2 ($19E8) - usuń BC bajtów spod HL
;
	ret			;
;
; ----------------------------------------------------------------------------
; J0645 / J064f - Bezpieczne wywołanie LOOK-VARS ($28B2) z ROM Spectrum
; w celu odnalezienia zmiennej BASIC-u (używane w INPUT *, SAVE DATA, LOAD DATA).
; Ustawia bit 4 w system_flags ($213A). W J064f zachowuje flagi (C=1 jeśli
; nie znaleziono) i HL zwrócone przez LOOK-VARS; jeśli wewnątrz LOOK-VARS
; wystąpił błąd RST 8, przekazuje go do J0462.
; ----------------------------------------------------------------------------
J0645:	ld	hl,$213A	; system_flags ($213A)
	set	4,(hl)		; Oznacz trwanie LOOK-VARS
	call	J031d		; cbas_i (J031d)
	defw	$28B2		; LOOK-VARS ($28B2)
;
J064f:	res	4,(hl)		; Skasuj flagę LOOK-VARS (bit 4) i CBAS (bit 0)
	res	0,(hl)		;
	pop	hl		; Zdejmij zapamiętane HL (z J0008)
	ex	(sp),hl		; Na szczycie stosu zostaje zapamiętane HL, a do HL trafia adres powrotu
	push	af		; Zachowaj flagi zwrócone przez LOOK-VARS!
	ld	de,J064f	; Sprawdź, czy powrót nastąpił normalnie pod J064f
	ex	de,hl		;
	and	a		;
	sbc	hl,de		;
	jp	nz,J0462	; Inny adres -> w LOOK-VARS wystąpił RST 8 (DE = adres błędu)
	pop	af		; Odtwórz flagi i HL z LOOK-VARS
	pop	hl		;
	ret			;
;
; ----------------------------------------------------------------------------
; J0663 - Sprawdza bit 7 zmiennej systemowej FLAGS (iy+$01).
; Wyjście: Z = 1 (tryb sprawdzania składni / SYNTAX), Z = 0 (tryb wykonania / RUN).
; ----------------------------------------------------------------------------
J0663:	bit	7,(iy+$01)	;
	ret			;
;
; ----------------------------------------------------------------------------
; J0668 / J066d / J0670 - Pobiera string ze stosu kalkulatora (STK-FETCH #2BF1)
; i kopiuje go (maks. 64 znaki = $40) do bufdat ($2000) lub pod HL (J0670),
; dopisując na końcu bajt zerowy ($00).
; Wyjście:
;   A, B = długość łańcucha + 1 (wliczając końcowe $00)
;   DE   = adres tuż za końcowym $00 w buforze docelowym
; ----------------------------------------------------------------------------
J0668:	call	J031d		; cbas_i (J031d)
	defw	$2BF1		; STK-FETCH ($2BF1) - zwraca DE=adres, BC=długość
;
J066d:	ld	hl,$2000	; copy_txt_to_buf (J066d) -> bufdat ($2000)
J0670:	push	hl		; Zachowaj adres docelowy bufora
	and	a		;
	ld	hl,$0040	; Maksymalna długość = 64 znaki ($40)
	sbc	hl,bc		;
	pop	hl		;
	jr	c,J0682		; Jeśli BC > 64 -> zapisz sam pusty znak $00
	ld	a,b		; Czy BC == 0 (pusty string)?
	or	c		;
	jr	z,J0682		; Tak -> zapisz samo $00
	ex	de,hl		; HL = źródło, DE = bufor docelowy
	ldir			; Skopiuj BC bajtów
	ex	de,hl		; HL = adres za skopiowanym tekstem
J0682:	ld	(hl),$00	; Dopisz terminator $00
	inc	hl		;
	inc	a		; A = długość + 1 (uwaga: po ldir A nadal ma len z 'or c' gdy B=0!)
	ld	b,a		; Zwróć długość całkowitą także w B
	ret			;
;
; ----------------------------------------------------------------------------
; J0688 (interact_i) - Pętla interakcji ze stacją FDD3000 podczas wykonywania
; komendy TOS. Odbiera bloki odpowiedzi ze stacji:
;   - $80: koniec wykonania komendy -> powrót (w reg_a $2102 jest kod wyniku/błędu)
;   - $81: wydrukuj komunikat z bufdat ($2000) i od razu odeślij LAST_K (komenda $91)
;   - $82: wydrukuj komunikat z bufdat, czekaj na naciśnięcie ENTER (port $BF, bit 0),
;          po czym odeślij LAST_K (komenda $91)
;   - $83: wydrukuj komunikat z bufdat, poczekaj aż klawiatura będzie pusta ($028E),
;          wczytaj nowy klawisz (J0015), wydrukuj go i odeślij jako $91
; ----------------------------------------------------------------------------
J0688:	call	J03ac		; interact_i (J0688) -> getheader_i (J03ac)
	jr	nc,J0688	; Jeśli odebrano blok danych ($D0), czekaj na blok komendy ($C0)
	ld	a,($2100)	; command ($2100) - sprawdź kod odpowiedzi ze stacji
	cp	$80		; $80 = zakończenie operacji
	ret	z		;
	cp	$83		; $83 = wydrukuj + czekaj na dowolny klawisz + echo znaku
	jr	z,J06b1		;
	cp	$82		; $82 = wydrukuj + czekaj na ENTER
	jr	z,J06a4		;
	cp	$81		; $81 = wydrukuj i natychmiast odeślij LAST_K
	jr	nz,J0688	; Inny kod -> odbieraj dalej
	call	J06d5		; Wypisz tekst z bufdat ($2000)
	jr	J06c8		; Odeślij $91
;
J06a4:	call	J06d5		; Wypisz tekst z bufdat ($2000)
J06a7:	ld	a,$BF		; Półwiersz ENTER..H (bit 0 = ENTER)
	in	a,($FE)		;
	bit	0,a		;
	jr	nz,J06a7	; Czekaj na wciśnięcie ENTER
	jr	J06c8		; Odeślij odpowiedź $91
;
J06b1:	call	J06d5		; Wypisz tekst z bufdat ($2000)
J06b4:	call	J031d		; cbas_i (J031d)
	defw	$028e		; KEYBOARD_SCANNING ($028e) - czekaj aż żaden klawisz nie jest wciśnięty
;
	inc	de		; DE = $FFFF oznacza brak wciśniętego klawisza (inc de -> 0)
	ld	a,d		;
	or	e		;
	jr	nz,J06b4	; Nadal coś wciśnięte -> czekaj
J06be:	call	J0015		; read_key (J0015) - wczytaj nowy klawisz
	jr	z,J06be		;
	call	J031d		; cbas_i (J031d)
	defw	$0010		; PRINT_CHAR ($0010) - wyświetl wybrany znak
;
J06c8:	ld	a,$91		; Kod odpowiedzi dla stacji: przesłanie znaku z klawiatury
	ld	($2100),a	; command ($2100)
	ld	a,($5C08)	; LAST_K ($5C08)
	call	J0364		; putcom_i (J0364)
	jr	J0688		; Wróć do oczekiwania na kolejny komunikat / $80
;
; ----------------------------------------------------------------------------
; J06d5 - Drukuje komunikat znajdujący się w buforze bufdat ($2000).
; ----------------------------------------------------------------------------
J06d5:	ld	hl,$2000	; bufdat ($2000)
	call	J03d8		; print_message (J03d8)
	ret			;
;
; ----------------------------------------------------------------------------
; J06dc / J06df - Standardowe wyjście po zakończeniu wykonania rozkazu TOS.
; J06dc wywołuje najpierw interact_i (J0688), a następnie J06df skacze pod wektor
; return_proc ($213D), który domyślnie wskazuje na J06e3.
; ----------------------------------------------------------------------------
J06dc:	call	J0688		; interact_i (J0688)
J06df:	ld	hl,($213D)	; return_proc ($213D) - domyślnie J06e3
	jp	(hl)		;
;
; ----------------------------------------------------------------------------
; J06e3 - Domyślna procedura powrotu do BASIC-u po wykonaniu komendy TOS ($213D).
;   1. Jeśli polecenie wykonano z trybu bezpośredniego (bit 7 PPC == 1, iy+$0C),
;      drukuje znak nowej linii.
;   2. Jeśli NMIADD_HI ($5CB1) != 0, zapisuje kod wyniku reg_a ($2102) pod
;      NMIADD_LO ($5CB0) i kończy bez wyświetlania komunikatu błędu (tryb cichy).
;   3. Jeśli reg_a == 0 -> pomyślny powrót przez J0480.
;   4. Jeśli reg_a != 0 -> drukuje dwa odstępy, komunikat błędu z error_message
;      ($210D), kolejne dwa odstępy i zgłasza błąd $0B w BASIC-u (J046a).
; ----------------------------------------------------------------------------
J06e3:	bit	7,(iy+$0C)	; Czy tryb bezpośredni (wysoki bajt PPC >= $80)?
	jr	z,J06ec		; Nie -> w programie nie dodawaj CR
	call	J0031		; Wydrukuj CR
J06ec:	ld	a,($2102)	; reg_a ($2102) - pobierz kod wyniku/błędu TOS
	ld	b,a		;
	ld	a,($5CB1)	; NMIADD_HI ($5CB1) - flaga cichego odbioru kodu błędu
	cp	$00		; Czy NMIADD_HI == 0?
	ld	a,b		; A = kod błędu z reg_a
	jr	nz,J0711	; NMIADD_HI != 0 -> zapisz kod błędu do $5CB0 i wróć bez komunikatu
	or	a		; Czy reg_a == 0 (brak błędu)?
	jp	z,J0480		; Tak -> czyste wyjście do BASIC
	call	J0031		; Błąd -> dwie puste linie, tekst z $210D, dwie puste linie
	call	J0031		;
	ld	hl,$210D	; error_message ($210D)
	call	J03d8		; print_message (J03d8)
	call	J0031		;
	call	J0031		;
	jp	J046a		; Przerwij BASIC błędem $0B
;
J0711:	ld	($5CB0),a	; NMIADD_LO ($5CB0) - przekaż kod błędu TOS programowi
	jp	J0480		; Powrót bez zgłaszania błędu BASIC
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu CAT * ["maska"] (adres #0717 z tablicy D026b).
;   - Jeśli tmp_1 == 0 (brak maski): wysyła komendę $0B (pełny katalog).
;   - Jeśli tmp_1 != 0 (podano maskę): kopiuje maskę do bufdat, wysyła putdat_i
;     i komendę $0C (katalog filtrowany).
; ----------------------------------------------------------------------------
	ld	a,($2134)	; tmp_1 ($2134)
	or	a		;
	jr	z,J072b		; Brak maski -> komenda $0B
	call	J0668		; Pobierz string maski do bufdat ($2000)
	call	J0395		; putdat_i (J0395) - wyślij maskę do stacji
	ld	a,$0C		; Komenda $0C = CAT z maską
J0725:	ld	($2100),a	; command ($2100) - wspólne wysyłanie komendy bez argumentów
	jp	J0364		; putcom_i (J0364)
;
J072b:	ld	a,$0B		; Komenda $0B = CAT bez maski
	jr	J0725		;
;
; ----------------------------------------------------------------------------
; J072f - Zapytanie stacji o status otwartego kanału (komenda $13).
; Pobiera numer kanału z tmp_1 ($2134), zapisuje w channel ($212E), wysyła
; komendę $13 i oczekuje bloku odpowiedzi ($C0).
; Wyjście: flagi z reg_f ($2101) (Z=1 jeśli kanał poprawnie odpytany, w bufdat
; znajduje się opis kanału: $2004 = tryb sekw./swob., $200C = dł. rekordu).
; ----------------------------------------------------------------------------
J072f:	ld	a,$13		; Komenda $13 = pobranie statusu kanału
	ld	($2100),a	; command ($2100)
	ld	a,($2134)	; tmp_1 ($2134)
	ld	($212E),a	; channel ($212E)
	call	J0364		; putcom_i (J0364)
J073d:	call	J03ac		; getheader_i (J03ac)
	jr	nc,J073d	; Czekaj na blok komendy ($C0)
	ret			;
;
; ----------------------------------------------------------------------------
; J0743 - Pomocnicze wyjście awaryjne z procedur kanałowych do return_proc ($213D).
; ----------------------------------------------------------------------------
J0743:	ld	hl,($213D)	; return_proc ($213D)
	ex	(sp),hl		;
	ret			;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu PRINT * #nr; expr$ [;AT rec] (adres #0748 z tablicy D026b).
;   1. Odpytuje kanał (J072f). W razie błędu kanału przerywa przez J0743.
;   2. Sprawdza bufdat_4 ($2004):
;      - != 0 (plik sekwencyjny): wymaga rec_num == 0 (bez AT), kopiuje string
;        do bufdat i wysyła dokładnie tyle bajtów ile ma string.
;      - == 0 (plik o dostępie swobodnym 'R'): pobiera długość rekordu z
;        bufdat_12 ($200C), wypełnia resztę rekordu spacjami ($20) i wysyła
;        stałą długość rekordu.
;   3. Wysyła dane (putdat_i) i komendę $0F (zapis rekordu na kanał B przy DE=rec_num).
; ----------------------------------------------------------------------------
	call	J072f		; Pobierz status kanału
	jr	nz,J0743	; Błąd kanału -> wyjście
	ld	a,($2004)	; bufdat_4 ($2004): 0 = dostęp swobodny, !=0 = sekwencyjny
	or	a		;
	jr	z,J0775		; Dostęp swobodny -> użyj stałej długości rekordu ($200C)
	ld	hl,($214B)	; rec_num ($214B) - dla pliku sekwencyjnego AT niedozwolone
	ld	a,h		;
	or	l		;
	jr	nz,J0743	; Jeśli rec_num != 0 -> przerwij
	call	J077f		; Wypełnij bufdat spacjami i skopiuj string ze stosu
	jr	nc,J0743	; Pusty string -> nic nie zapisuj
	ld	($214B),bc	; rec_num ($214B)
	ld	a,c		; A = faktyczna długość stringu (do 256 -> 0)
J0764:	call	J0395		; putdat_i (J0395) - wyślij A bajtów z bufdat ($2000)
	ld	c,$00		;
	ld	a,($2134)	; tmp_1 ($2134) -> B = numer kanału
	ld	b,a		;
	ld	de,($214B)	; rec_num ($214B) -> DE = numer rekordu (lub dł.)
	ld	a,$0F		; Komenda $0F = zapis rekordu na kanał
	jr	J0725		; Wyślij komendę
;
J0775:	ld	a,($200C)	; bufdat_12 ($200C) - zadeklarowana długość rekordu
	push	af		;
	call	J077f		; Wypełnij bufdat spacjami i skopiuj string (dopełniony spacjami!)
	pop	af		; A = długość rekordu z kanału
	jr	J0764		;
;
; ----------------------------------------------------------------------------
; J077f - Wypełnia cały bufor bufdat ($2000, 256 bajtów) spacjami ($20),
; pobiera string ze stosu kalkulatora (STK-FETCH #2BF1) i kopiuje maksymalnie
; 256 bajtów na początek bufdat ($2000).
; Wyjście:
;   Carry = 0 : string był pusty (BC == 0)
;   Carry = 1 : skopiowano BC bajtów (1..256) do bufdat ($2000)
; ----------------------------------------------------------------------------
J077f:	ld	hl,$2000	; bufdat ($2000)
	ld	b,$00		; 256 bajtów
J0784:	ld	(hl),$20	; Wypełnij spacjami ($20)
	inc	hl		;
	djnz	J0784		;
	call	J031d		; cbas_i (J031d)
	defw	$2BF1		; STK-FETCH ($2BF1) - DE=adres, BC=długość
;
	ld	a,b		; Czy długość == 0?
	or	c		;
	jr	nz,J0793	; Nie -> kopiuj
	ret			; Pusty string -> powrót z C = 0
;
J0793:	ld	a,b		; Jeśli długość >= 256, przytnij do 256 ($0100)
	or	a		;
	jr	z,J079a		;
	ld	bc,$0100	;
J079a:	push	bc		;
	ld	hl,$2000	; bufdat ($2000)
	ex	de,hl		; HL = źródło, DE = $2000
	ldir			; Skopiuj BC bajtów
	pop	bc		; Zwróć skopiowaną długość w BC
	scf			; C = 1 (dane gotowe)
	ret			;
;
; ----------------------------------------------------------------------------
; J07a4 (kod $20 w D00c5) - Kompletna obsługa rozkazu INPUT * #nr; var$ [;AT rec].
; Zastępuje standardowy przepływ J00b8 (stąd $00, $0000 za $FE w D026b):
;   1. Wyszukuje zmienną w VARS za pomocą LOOK-VARS (J0645). Obsługuje zarówno
;      istniejącą prostą zmienną tekstową (np. a$), jak i tworzenie nowej.
;   2. Sprawdza typ zmiennej (prosty string: bit 6 i 5 w C == %01).
;   3. Parsuje opcjonalne ';AT rec_num' (J0182), oznacza składnię OK (J0149)
;      i zdejmuje 16 bajtów ($10) ze stosu ROM Spectrum (J0347 -> obsługa SYNTAX/RUN).
;   4. W trybie RUN odpytuje kanał (J072f), wczytuje rekord przez getrec_i (J0d94),
;      usuwa starą wartość zmiennej (J0629), rezerwuje nowe miejsce przez
;      MAKE_ROOM (J081f) i zapisuje odczytany ciąg w VARS BASIC-u.
; ----------------------------------------------------------------------------
J07a4:	call	J0645		; LOOK-VARS ($28B2) - znajdź zmienną pod CH_ADD
	ld	a,(hl)		;
	jr	nc,J07bc	; C=0 -> zmienna już istnieje w VARS
	cp	$61		; C=1 -> nowa zmienna; sprawdź pierwszy znak nazwy
	jr	c,J07b0		;
	sub	$20		; Zamień małą literę na wielką
J07b0:	or	$80		; Bit 7 = 1 oznacza nowo tworzoną zmienną (brak starej do usunięcia)
	ld	b,a		;
	inc	hl		; Sprawdź, czy drugi znak nazwy to '$'
	ld	a,(hl)		;
	cp	$24		; '$'
	jp	nz,J046a	; Nie -> niepoprawna nazwa zmiennej tekstowej
	dec	hl		; Cofnij na pierwszy znak nazwy
	ld	a,b		;
J07bc:	ld	($2136),a	; tmp_2 ($2136) - zachowaj kod nazwy (bit 7: 0=istniała, 1=nowa)
	ld	($2149),hl	; txt_addr ($2149) - zachowaj adres zmiennej w VARS
	bit	7,(hl)		; Jeśli zmienna istniała, sprawdź typ (bit 7 nazwy == 0?)
	jr	z,J07ce		; (uwaga: tu dla istniejącej prostej zmiennej bit 7 jest 0,
	inc	hl		;  ale dla tablicy / krótkiej? jeśli bit 7==1 sprawdza czy len==1!)
	inc	hl		;
	inc	hl		;
	ld	a,(hl)		;
	dec	a		;
	jp	nz,J046a	;
J07ce:	ld	a,c		; C z LOOK-VARS: bity 6-5 muszą wynosić %01 ($40) = prosty string
	and	$60		;
	cp	$40		;
	jp	nz,J046a	; Błąd typu zmiennej (np. zmienna liczbowa lub tablica)
	call	J0182		; Parsuj opcjonalne '; AT nr_rekordu' -> rec_num ($214B)
	call	J0149		; Ustaw bit 1 system_flags (składnia OK)
	ld	b,$10		; Usuń 16 bajtów ramek stosu ROM (i obsłuż tryb SYNTAX -> $1BF4)
	call	J0347		;
	; --- Poniższy kod wykonuje się wyłącznie w trybie RUN ---
	ld	hl,J06df	; Ustaw adres powrotu po wykonaniu na J06df (return_proc)
	push	hl		;
	call	J072f		; Odpytaj status kanału (komenda $13)
	ret	nz		; Błąd kanału -> powrót do return_proc
	ld	a,($2004)	; bufdat_4 ($2004): 0 = dostęp swobodny, !=0 = sekwencyjny
	or	a		;
	jr	nz,J0818	; Plik sekwencyjny -> odczyt z DE=0, C=$FF (do końca rekordu/linii)
	ld	a,($2134)	; Plik swobodny: A = kanał, DE = rec_num, C = 0
	ld	de,($214B)	; rec_num ($214B)
	ld	c,$00		;
J07f8:	call	J0d94		; getrec_i (J0d94) - pobierz rekord do bufdat ($2000), BC = długość
	push	bc		; Zachowaj długość odczytanych danych
	call	J0629		; Usuń poprzednią wartość zmiennej z VARS (jeśli istniała)
	pop	bc		;
	call	J081f		; Zarezerwuj BC + 3 bajty tuż przed E_LINE ($5C59) przez MAKE_ROOM
	ld	a,($2136)	; tmp_2 ($2136) - zapisz nagłówek nowej zmiennej w VARS
	and	$7F		; Wyczyść bit 7, zostaw kod nazwy zmiennej (np. 'A'|$40)
	ld	(hl),a		; Bajt 0: identyfikator zmiennej
	inc	hl		;
	ld	(hl),c		; Bajt 1-2: długość stringu (little-endian)
	inc	hl		;
	ld	(hl),b		;
	inc	hl		;
	ld	de,$2000	; bufdat ($2000) -> kopiuj treść stringu z bufdat do VARS
	ex	de,hl		;
	ld	a,b		; Jeśli BC == 0, nic nie kopiuj
	or	c		;
	ret	z		;
	ldir			; Skopiuj BC bajtów do zmiennej
	ret			;
;
J0818:	ld	de,$0000	; Dla pliku sekwencyjnego: DE = 0, C = $FF
	ld	c,$FF		;
	jr	J07f8		;
;
; ----------------------------------------------------------------------------
; J081f - Rezerwuje (BC + 3) bajtów wolnego miejsca na końcu obszaru zmiennych
; BASIC-u (tuż przed E_LINE $5C59) za pomocą MAKE_ROOM ($1655).
; Wejście: BC = długość samych danych zmiennej.
; Wyjście: HL = początek zarezerwowanego bloku (do wpisania nagłówka 3B + danych),
;          BC = oryginalna wartość BC (zachowana).
; ----------------------------------------------------------------------------
J081f:	push	bc		; Zachowaj długość danych BC
	ld	a,c		; BC = BC + 3 (na nagłówek zmiennej: nazwa + 2B długość)
	add	a,$03		;
	ld	c,a		;
	jr	nc,J0827	;
	inc	b		;
J0827:	ld	hl,($5C59)	; E_LINE ($5C59)
	dec	hl		; Wstaw miejsce przed znacznikiem końca VARS ($80)
	push	hl		;
	call	J031d		; cbas_i (J031d)
	defw	$1655		; MAKE_ROOM ($1655) - przesuwa E_LINE i robi miejsce o wielkości BC
;
	pop	hl		; Odzyskaj adres początku zarezerwowanego miejsca (E_LINE - 1)
	pop	bc		; Odzyskaj długość danych BC
	ret			;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu GOSUB * ["komenda"] [D] (adres #0834 z tablicy D026b).
; Wysyła komendę $0A z parametrem z tmp_1 ($2134). Jeśli w tmp_4 ($2139)
; zapisano flagę obecności argumentu tekstowego (np. "komenda"), czeka na
; odpowiedź stacji (J0e7e), a następnie pobiera string do bufdat i wysyła
; komendę $07 (wspólny kod z GOTO * poniżej).
; ----------------------------------------------------------------------------
	ld	a,$0A		; Komenda $0A = inicjacja GOSUB *
	call	J0725		; Wyślij komendę z A = $0A
	ld	a,($2139)	; tmp_4 ($2139) - czy podano ciąg znaków?
	or	a		;
	ret	z		; Nie -> powrót do J06dc (interact_i)
	call	J0e7e		; Czekaj na odpowiedź ze stacji (komenda $80)
	jp	nz,J06df	; Błąd -> powrót przez return_proc
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu GOTO * "komenda" [D] (adres #0844 z tablicy D026b).
; Pobiera string ze stosu kalkulatora do bufdat ($2000), wysyła go do stacji
; i przesyła komendę $07 z parametrem A = tmp_1 ($2134: 1 dla 'D', 0 bez 'D').
; ----------------------------------------------------------------------------
	call	J0668		; Pobierz string do bufdat ($2000)
	call	J0395		; putdat_i (J0395) - wyślij string
	ld	a,$07		; Komenda $07 = GOTO * / wykonanie polecenia na stacji
	jr	J0855		;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu DRAW * (adres #084E z tablicy D026b).
; Wysyła bezparametrową komendę $09 do stacji FDD3000.
; ----------------------------------------------------------------------------
	ld	a,$09		; Komenda $09 = DRAW *
	jp	J0725		;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu RESTORE * #nr (adres #0853 z tablicy D026b).
; Wysyła komendę $16 z parametrem A = tmp_1 ($2134) (wybór napędu / nr).
; ----------------------------------------------------------------------------
	ld	a,$16		; Komenda $16 = RESTORE *
J0855:	ld	($2100),a	; command ($2100) - wspólne wysłanie komendy z A = tmp_1
	ld	a,($2134)	; tmp_1 ($2134)
	jp	J0364		; putcom_i (J0364)
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu NEXT * ["arg"] (adres #085E; nieosiągalny przez błąd $FF
; w tablicy D026b). Bez argumentu wysyła komendę $1F; z argumentem wysyła
; string przez putdat_i i komendę $20.
; ----------------------------------------------------------------------------
	ld	a,($2134)	; tmp_1 ($2134)
	and	a		;
	ld	a,$1F		; Komenda $1F = NEXT * bez argumentu
	jp	z,J0725		;
	call	J0668		; Pobierz string do bufdat ($2000)
	call	J0395		; putdat_i (J0395)
	ld	a,$20		; Komenda $20 = NEXT * z argumentem
	jp	J0725		;
;
; ----------------------------------------------------------------------------
; J0872 (kod $1E w D00c5) - Parser i obsługa rozkazu LIST * [# [nr]].
; Obsługuje trzy warianty:
;   - LIST *       -> komenda $03
;   - LIST * #     -> komenda $0E
;   - LIST * # nr  -> komenda $0D (numer przekazywany w reg_b $2104)
; Sama zdejmuje 14 bajtów ($0E) ramek stosu ROM (J0347) i ustawia powrót J06dc.
; ----------------------------------------------------------------------------
J0872:	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	a,(hl)		;
	cp	$23		; Czy podano '#'?
	jr	z,J0894		; Tak -> parsuj wariant z '#'
	call	J0265		; Brak '#' -> musi być koniec instrukcji (CR lub ':')
	jp	nz,J046a	; Nie -> błąd składni
	ld	a,$03		; Komenda $03 = LIST *
J0882:	ld	($2100),a	; command ($2100) - wspólne wyjście dla wariantów LIST *
	ld	b,$0E		; Usuń 14 bajtów ramek stosu ROM Spectrum
	call	J0347		;
	ld	hl,J06dc	; Adres powrotu: interact_i -> return_proc
	push	hl		;
	call	J0149		; Ustaw bit 1 system_flags (poprawna składnia)
	jp	J037c		; Wyślij blok komendy ($2100-$210C) do stacji
;
J0894:	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020) - pobierz znak po '#'
;
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	a,(hl)		;
	call	J0265		; Czy koniec instrukcji zaraz po '#'?
	jr	nz,J08a6	; Nie -> parsuj numer kanału/urządzenia
	ld	a,$0E		; Komenda $0E = LIST * #
	jr	J0882		;
;
J08a6:	call	J0223		; Parsuj wyrażenie liczbowe przez SCANNING
	jp	z,J046c		; Jeśli string zamiast liczby -> błąd (uwaga: A nieustawione -> J046c)
	call	J0663		; Tryb SYNTAX czy RUN?
	jr	z,J0882		; W trybie SYNTAX skocz do J0882 (J0347 wyjdzie przez $1BF4)
	call	J0241		; W trybie RUN: pobierz 8-bitowy numer (FIND_INT1)
	ld	($2104),a	; reg_b ($2104) - przekaż numer w rejestrze B komendy
	ld	a,$0D		; Komenda $0D = LIST * #nr
	jr	J0882		;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu ERASE * "nazwa" [N] (adres #08BB z tablicy D026b).
; Wysyła nazwę pliku w bufdat i komendę $04 (parametr tmp_1: 1 dla 'N', 0 bez).
; ----------------------------------------------------------------------------
	call	J0668		; Pobierz nazwę pliku do bufdat ($2000)
	call	J0395		; putdat_i (J0395)
	ld	a,$04		; Komenda $04 = ERASE *
	jp	J0855		;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu DIM * "nazwa" (adres #08C6 z tablicy D026b).
; Wysyła nazwę pliku i komendę $02 z A = 0 (sprawdzenie pliku / rozmiaru).
; ----------------------------------------------------------------------------
	call	J0668		; Pobierz nazwę pliku do bufdat ($2000)
	call	J0395		; putdat_i (J0395)
	ld	a,$02		; Komenda $02 = zapytanie o plik (DIM *)
	ld	($2100),a	; command ($2100)
	xor	a		; A = 0
	jp	J0364		; putcom_i (J0364)
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu CLOSE * [nr] (adres #08D5 z tablicy D026b).
; Jeśli tmp_1 < $80: zamyka konkretny kanał (komenda $01 z A = tmp_1).
; Jeśli tmp_1 >= $80 (brak numeru): zamyka wszystkie kanały (komenda $1D).
; ----------------------------------------------------------------------------
	ld	a,($2134)	; tmp_1 ($2134)
	cp	$80		; Czy podano numer kanału (< $80)?
	jr	nc,J08e1	; Nie -> zamknij wszystkie kanały ($1D)
	ld	a,$01		; Komenda $01 = zamknij kanał
J08de:	jp	J0855		; Wyślij z A = tmp_1
;
J08e1:	ld	a,$1D		; Komenda $1D = zamknij wszystkie kanały
	jr	J08de		;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu OPEN * nr;"nazwa";I|O|A|R[;rek] (adres #08E5 z D026b).
; Mapuje literę trybu z tmp_2 ($2136) na kod bitowy w rejestrze D:
;   'I' ($49) -> D = 1 (bit 0 = odczyt / Input)
;   'O' ($4F) -> D = 2 (bit 1 = zapis / Output)
;   'R' ($52) -> D = 3 (bity 0+1 = dostęp swobodny / Random)
;   'A' ($41) -> D = 0 (dopisywanie / Append)
; Jeśli podano długość rekordu (bit 3 system_flags $213A), ustawia E = 0 oraz
; IX = rec_num ($214B); w przeciwnym razie E = 1. Wysyła nazwę i komendę $00.
; ----------------------------------------------------------------------------
	ld	a,($2136)	; tmp_2 ($2136) - litera trybu otwarcia
	ld	d,$00		; Domyślnie D = 0 (dla 'A')
	cp	$49		; 'I' (Input)?
	jr	nz,J08f2	;
	set	0,d		; D = 1
	jr	J0909		;
;
J08f2:	cp	$4F		; 'O' (Output)?
	jr	nz,J08fa	;
	set	1,d		; D = 2
	jr	J0909		;
;
J08fa:	cp	$52		; 'R' (Random)?
	jr	nz,J0904	;
	set	0,d		; D = 3
	set	1,d		;
	jr	J0909		;
;
J0904:	cp	$41		; 'A' (Append)?
	jp	nz,J046a	; Inny znak -> błąd
J0909:	ld	a,d		;
	ld	($2136),a	; tmp_2 ($2136) - zachowaj zakodowany tryb
	call	J031d		; cbas_i (J031d)
	defw	$2BF1		; STK-FETCH ($2BF1) - pobierz nazwę pliku ze stosu
;
	call	J066d		; copy_txt_to_buf (J066d) - skopiuj nazwę do bufdat ($2000)
	call	J0395		; putdat_i (J0395) - wyślij nazwę do stacji
	ld	e,$01		; E = 1 (domyślnie bez jawnej długości rekordu)
	ld	a,($213A)	; system_flags ($213A)
	bit	3,a		; Czy podano długość rekordu?
	jr	z,J0926		; Nie -> zostaw E = 1
	dec	e		; Tak -> E = 0, IX = długość rekordu z rec_num ($214B)
	ld	ix,($214B)	; rec_num ($214B)
J0926:	ld	a,($2136)	; tmp_2 ($2136) -> D = tryb otwarcia (0..3)
	ld	d,a		;
	ld	a,$00		; Komenda $00 = OPEN (numer kanału z tmp_1 w A)
	jp	J0855		;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu MOVE * "źródło" TO "cel" (adres #092F z D026b) oraz wspólna
; procedura J0943 wysyłająca dwa łańcuchy znaków w jednym bloku bufdat ($2000).
;   - MOVE * (#092F) ustawia parametry dolnego ekranu (ECHO_E, DF_CCL, S_POSNL)
;     i wysyła komendę $06.
;   - LET * (#0969) wysyła komendę $05 (zmiana nazwy pliku).
;   - FORMAT * ... TO ... (#0E9E) wywołuje J0943 z komendą $11.
; Układ danych w bufdat ($2000) wysyłany przez J0943:
;   [pierwszy string] $00 [drugi string] $00
; (łączna długość obu łańcuchów + dwa bajty $00).
; ----------------------------------------------------------------------------
	ld	hl,$1720	; Wiersz 23, kolumna 32 (ustawienia dolnej części ekranu)
	ld	($5C82),hl	; ECHO_E ($5C82)
	ld	hl,$50E0	; Adres w pamięci ekranu dla dolnej linii
	ld	($5C86),hl	; DF_CCL ($5C86)
	ld	hl,$1721	; Pozycja kursora dolnego ekranu
	ld	($5C8A),hl	; S_POSNL ($5C8A)
	ld	a,$06		; Komenda $06 = MOVE * (kopiowanie pliku)
J0943:	ld	($2100),a	; command ($2100) - wspólna ścieżka dla MOVE ($06), LET ($05), FORMAT ($11)
	call	J031d		; cbas_i (J031d)
	defw	$2BF1		; STK-FETCH ($2BF1) - pobierz DRUGI string (ze szczytu stosu)
;
	ld	hl,$2080	; Tymczasowo skopiuj drugi string do bufdat+$80 ($2080)
	push	bc		; Zachowaj jego długość (BC) i adres ($2080)
	push	hl		;
	call	J0670		; Kopiuj do $2080; zwraca A = len2+1
	call	J0668		; Pobierz PIERWSZY string do bufdat ($2000); DE = koniec za $00, A = len1+1
	ex	de,hl		; DE = miejsce w bufdat tuż za pierwszym $00
	pop	hl		; HL = $2080 (drugi string)
	pop	bc		; BC = len2 (długość drugiego stringu)
	add	a,c		; A = (len1 + 1) + len2
	inc	a		; A = len1 + 1 + len2 + 1 (pełna długość bufora)
	ldir			; Sklej drugi string za pierwszym
	ex	de,hl		;
	ld	(hl),$00	; Dopisz końcowy bajt $00 (na wypadek BC==0 lub za tekstem)
	call	J0395		; putdat_i (J0395) - wyślij A bajtów z bufdat
	ld	a,($2102)	; reg_a ($2102) - parametr A komendy (np. dla FORMAT $11)
	jp	J0364		; putcom_i (J0364)
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu LET * "nowa" TO "stara" (adres #0969 z D026b).
; Wysyła komendę $05 (zmiana nazwy / RENAME) z dwoma nazwami w bufdat.
; ----------------------------------------------------------------------------
	ld	a,$05		; Komenda $05 = LET * (RENAME)
	jr	J0943		;
;
; ----------------------------------------------------------------------------
; J096d (kod $1A w D00c5) - Parser składni rozkazu SAVE * "nazwa" [...] [N].
; Po nazwie pliku rozpoznaje opcjonalny typ zapisywanych danych:
;   - LINE ($CA) linia    -> file_type = 2
;   - CODE ($AF) adr, dł  -> file_type = 3
;   - SCREEN$ ($AA)       -> file_type = 4
;   - DATA ($E4) tablica()-> file_type = 5, adres zmiennej w rec_len ($2145)
;   - brak specyfikatora  -> file_type = kod znaku spod CH_ADD (BASIC bez autostartu)
; Na końcu przechodzi do J01ca (sprawdza opcjonalną flagę 'N' = nadpisz bez pytania).
; ----------------------------------------------------------------------------
J096d:	call	J0223		; Parsuj nazwę pliku (wyrażenie stringowe)
	jr	nz,J098b	; Jeśli nie string -> błąd składni
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	a,(hl)		; Pobierz token po nazwie pliku
	ld	($2133),a	; file_type ($2133)
	cp	$CA		; Token LINE ($CA)?
	jr	z,J098e		;
	cp	$AF		; Token CODE ($AF)?
	jr	z,J099c		;
	cp	$AA		; Token SCREEN$ ($AA)?
	jr	z,J09bc		;
	cp	$E4		; Token DATA ($E4)?
	jr	z,J09c5		;
	jr	J09e5		; Brak specyfikatora -> zapis programu BASIC bez autostartu
;
J098b:	jp	J046a		; Błąd składni ($0B)
;
J098e:	call	J031d		; cbas_i (J031d) - wariant LINE <numer_linii>
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	call	J0223		; Parsuj wyrażenie liczbowe (numer linii startowej)
	jr	z,J098b		; Jeśli string -> błąd
	ld	a,$02		; file_type = 2 (BASIC + LINE)
	jr	J09e5		;
;
J099c:	call	J031d		; cbas_i (J031d) - wariant CODE <adres>,<długość>
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	call	J0223		; Parsuj adres startowy
	jr	z,J098b		;
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	a,(hl)		;
	cp	$2C		; Wymagaj przecinka ',' ($2C)
	jr	nz,J098b	;
	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	call	J0223		; Parsuj długość bloku CODE
	jr	z,J098b		;
	ld	a,$03		; file_type = 3 (CODE)
	jr	J09e5		;
;
J09bc:	call	J031d		; cbas_i (J031d) - wariant SCREEN$
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	ld	a,$04		; file_type = 4 (SCREEN$)
	jr	J09e5		;
;
J09c5:	call	J031d		; cbas_i (J031d) - wariant DATA <tablica>()
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	call	J0645		; LOOK-VARS ($28B2) - znajdź tablicę w VARS
	jr	c,J098b		; Nie znaleziono zmiennej -> błąd
	ld	a,c		; Sprawdź typ zmiennej (tablica liczbowa: bity 6-5 = %00,
	and	$60		; lub tablica znakowa: bity 6-5 = %10 -> $40? uwaga:
	jr	z,J09d8		; w LOOK-VARS: %00=liczba, %10($40)=string, %11($60)=tablica!)
	cp	$40		; (tu: akceptuje %00 lub %01/$40, tj. tablica num./znak. wg nazwy)
	jr	nz,J098b	;
J09d8:	ld	($2145),hl	; rec_len ($2145) - zachowaj adres opisu tablicy w VARS
	ld	hl,($5C5D)	; CH_ADD ($5C5D) - pomiń nawiasy '()' po nazwie tablicy
	inc	hl		;
	inc	hl		;
	ld	($5C5D),hl	; CH_ADD ($5C5D)
	ld	a,$05		; file_type = 5 (DATA)
J09e5:	ld	($2133),a	; file_type ($2133)
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	jp	J01ca		; Sprawdź opcjonalną flagę 'N' przed końcem instrukcji
;
; ----------------------------------------------------------------------------
; Procedura wykonawcza rozkazu SAVE * (adres #09EE z tablicy D026b).
; Na podstawie file_type ($2133) przygotowuje parametry dla savep_i (J0a61):
;   - file_type 2 (LINE): linia autostartu z FIND_INT2 -> HL, PROG..E_LINE -> DE/BC, A=0
;   - file_type 3 (CODE): długość -> BC, adres -> DE, HL=0, A=3
;   - file_type 4 (SCREEN$): długość=$1B00, adres=$4000, HL=0, A=3
;   - file_type 5 (DATA): długość i adres danych tablicy z VARS, A=1 (num) lub A=2 (chr$)
;   - inny (BASIC bez LINE): HL=0, PROG..E_LINE -> DE/BC, A=0
; Uwaga: adres powrotu z J00b8 (J06dc) zostaje podmieniony na J06df (pomija interact_i).
; ----------------------------------------------------------------------------
	ld	hl,J06df	; Podmień powrót na J06df (bez interact_i, bo savep_i sam kończy)
	ex	(sp),hl		;
	ld	a,($2133)	; file_type ($2133)
	cp	$05		; DATA?
	jp	z,J0a47		;
	cp	$04		; SCREEN$?
	jp	z,J0a3d		;
	cp	$03		; CODE?
	jp	z,J0a28		;
	cp	$02		; BASIC z LINE?
	jp	z,J0a22		;
	ld	hl,$0000	; BASIC bez LINE: linia startowa = 0
	push	hl		;
J0a0d:	call	J0668		; Pobierz nazwę pliku do bufdat (długość+1 w A)
	ex	af,af		; Zachowaj A (długość nazwy) w A'
	ld	hl,($5C53)	; PROG ($5C53) -> DE = początek programu BASIC
	ex	de,hl		;
	ld	hl,($5C59)	; E_LINE ($5C59) -> BC = E_LINE - PROG - 1 (dł. programu + VARS)
	scf			;
	sbc	hl,de		;
	ld	b,h		;
	ld	c,l		;
	pop	hl		; HL = linia startowa (0 lub z LINE)
	ld	a,$00		; Typ pliku w nagłówku: 0 = program BASIC
	jr	J0a61		; savep_i (J0a61)
;
J0a22:	call	J024b		; Pobierz numer linii autostartu (FIND_INT2 -> BC)
	push	bc		;
	jr	J0a0d		;
;
J0a28:	call	J024b		; Pobierz długość CODE -> BC (ze szczytu stosu)
	push	bc		;
	call	J024b		; Pobierz adres startowy CODE -> BC
	push	bc		;
J0a30:	call	J0668		; Pobierz nazwę pliku do bufdat
	ex	af,af		; Zachowaj długość nazwy w A'
	pop	de		; DE = adres startowy
	pop	bc		; BC = długość
	ld	hl,$0000	; HL = 0
	ld	a,$03		; Typ pliku w nagłówku: 3 = CODE / SCREEN$
	jr	J0a61		; savep_i (J0a61)
;
J0a3d:	ld	hl,$1B00	; SCREEN$: długość 6912 bajtów ($1B00)
	push	hl		;
	ld	hl,$4000	; SCREEN$: adres ekranu ($4000)
	push	hl		;
	jr	J0a30		;
;
J0a47:	call	J0668		; DATA: pobierz nazwę pliku do bufdat
	ex	af,af		; Zachowaj długość nazwy w A'
	ld	hl,($2145)	; rec_len ($2145) - adres tablicy w VARS
	bit	6,(hl)		; Bit 6 nazwy tablicy: 0 = liczbowa (typ 1), 1 = znakowa (typ 2)
	ld	a,$01		;
	jr	z,J0a56		;
	ld	a,$02		;
J0a56:	inc	hl		; Odczytaj 16-bitowy rozmiar tablicy (offset +1, +2)
	ld	c,(hl)		;
	inc	hl		;
	ld	b,(hl)		;
	dec	hl		; Cofnij HL na bajt +1 (zapisujemy długość tablicy + jej dane)
	inc	bc		; +2 bajty na pole długości tablicy
	inc	bc		;
	ex	de,hl		; DE = adres danych tablicy
	ld	hl,$0000	;
;
; ----------------------------------------------------------------------------
; J0a61 (savep_i) - Zapis pliku na dysk FDD3000.
; Wejście:
;   bufdat ($2000) : nazwa pliku zakończona $00
;   A' : długość nazwy pliku + 1 (dla putdat_i)
;   A  : typ pliku (0=BASIC, 1=tablica num., 2=tablica znak., 3=CODE/SCREEN$)
;   BC : długość danych w bajtach
;   DE : adres początkowy danych w pamięci ZX Spectrum
;   HL : linia autostartu (dla BASIC) lub 0
; Działanie:
;   1. Przydziela kanał roboczy (komenda $12 -> channel $212E), wysyła nazwę.
;   2. Sprawdza czy plik istnieje (komenda $02). Jeśli istnieje (kod $23) i nie
;      podano flagi 'N' (tmp_1 == 0), pyta "Supersede (Y/N) ?".
;   3. Otwiera plik do zapisu (J0b3f -> komenda $00, DE=$0201).
;   4. Tworzy w bufdat 7-bajtowy (BASIC) lub 5-bajtowy (inne) nagłówek i wysyła
;      go komendą $0F.
;   5. Wysyła zawartość bloku przez wrmem_i (J0b54), po czym zamyka kanał (J0b46).
; ----------------------------------------------------------------------------
J0a61:	push	hl		; savep_i (J0a61) - zachowaj parametry na stosie
	push	de		;
	push	bc		;
	push	af		;
	ld	($2147),de	; rec_addr ($2147) - adres danych do zapisu
	ld	($2145),bc	; rec_len ($2145) - długość danych do zapisu
	ld	a,$12		; Komenda $12 = przydzielenie kanału systemowego
	ld	($2100),a	; command ($2100)
	call	J0364		; putcom_i (J0364)
	call	J0e7e		; Czekaj na odpowiedź ze stacji
	jr	nz,J0ac9	; Błąd -> zakończ przez J0b36
	ld	a,($2104)	; reg_b ($2104) - numer przydzielonego kanału
	ld	($212E),a	; channel ($212E)
	ex	af,af		; Odzyskaj długość nazwy pliku z A'
	call	J0395		; putdat_i (J0395) - wyślij nazwę pliku z bufdat
	ld	a,$02		; Komenda $02 = sprawdź czy plik istnieje na dysku
	ld	($2100),a	; command ($2100)
	ld	a,$01		;
	call	J0b4e		; Wyślij komendę z channel i czekaj na odpowiedź
	jr	z,J0ad9		; Plik nie istnieje / OK -> otwórz i zapisz
	cp	$21		; Kody $20, $21 = warianty braku/dozwolonego zapisu -> kontynuuj
	jr	z,J0ad9		;
	cp	$20		;
	jr	z,J0ad9		;
	cp	$23		; Kod $23 = plik już istnieje na dysku!
	jr	nz,J0ac9	; Inny błąd -> przerwij
	ld	a,($2134)	; tmp_1 ($2134) - czy podano flagę 'N' (nadpisz bez pytania)?
	and	a		;
	jr	nz,J0ad1	; Tak ('N') -> pomiń pytanie "Supersede (Y/N) ?"
	ld	hl,$210D	; error_message ($210D) - najpierw wypisz ew. komunikat ze stacji
	push	hl		;
	call	J03d8		; print_message (J03d8)
	ld	a,$81		; Wpisz "Supersede (Y/N) ? " do error_message ($210D)
	ld	($2102),a	; reg_a ($2102)
	call	J0421		;
	pop	hl		;
	call	J03d8		; Wyświetl "Supersede (Y/N) ? "
J0ab5:	call	J0015		; read_key (J0015) - czekaj na klawisz 'Y' lub 'N'
	cp	$59		; 'Y'?
	jr	z,J0acc		; Tak -> potwierdzono nadpisanie
	cp	$4E		; 'N'?
	jr	nz,J0ab5	; Inny klawisz -> pytaj dalej
	call	J031d		; cbas_i (J031d) - wydrukuj 'N'
	defw	$0010		; PRINT_CHAR ($0010)
;
	xor	a		; Wyzeruj reg_a (użytkownik anulował, bez dodatkowego błędu)
	ld	($2102),a	; reg_a ($2102)
J0ac9:	jp	J0b36		; Zdejmij parametry ze stosu i wyjdź
;
J0acc:	call	J031d		; cbas_i (J031d) - wydrukuj 'Y'
	defw	$0010		; PRINT_CHAR ($0010)
;
J0ad1:	call	J0b3f		; Otwórz istniejący plik (DE=$0201) i zamknij go (nadpisanie/kasowanie)
	call	z,J0b46		;
	jr	nz,J0ac9	; Błąd -> wyjdź
J0ad9:	call	J0b3f		; Otwórz nowy plik do zapisu (komenda $00, DE=$0201)
	jr	nz,J0ac9	;
	pop	af		; Odzyskaj ze stosu: AF (typ), BC (długość), DE (start), HL (linia)
	pop	bc		;
	pop	de		;
	pop	hl		;
	push	hl		; (zostaw kopię na stosie na czas zakończenia savep_i)
	push	de		;
	push	bc		;
	push	af		;
	ld	($2000),a	; bufdat[0] = typ pliku (0..3)
	cp	$00		; Czy to program BASIC (typ 0)?
	jr	nz,J0b01	; Nie -> nagłówek 5-bajtowy
	ld	($2001),hl	; bufdat[1..2] = linia autostartu (BASIC)
	ld	hl,($5C4B)	; VARS ($5C4B)
	and	a		;
	sbc	hl,de		; VARS - PROG = długość samej części programowej (bez zmiennych)
	ld	($2005),hl	; bufdat[5..6] = długość samego programu
	ld	($2003),bc	; bufdat[3..4] = długość całkowita (PROG..E_LINE)
	ld	a,$07		; Długość nagłówka BASIC = 7 bajtów
	jr	J0b0b		;
;
J0b01:	ld	($2001),bc	; bufdat[1..2] = długość bloku (CODE/DATA/SCREEN$)
	ld	($2003),de	; bufdat[3..4] = adres początkowy
	ld	a,$05		; Długość nagłówka = 5 bajtów
J0b0b:	ld	($212D),a	; header_len ($212D)
	call	J0395		; putdat_i (J0395) - wyślij nagłówek z bufdat
	ld	a,($212E)	; channel ($212E)
	ld	b,a		;
	ld	c,$00		;
	ld	d,c		;
	ld	a,($212D)	; header_len ($212D) -> E = długość nagłówka
	ld	e,a		;
	ld	a,$0F		; Komenda $0F = zapisz nagłówek pliku na kanał
	ld	($2100),a	; command ($2100)
	call	J0b4e		;
	jr	nz,J0b2c	; Błąd zapisu nagłówka -> zamknij kanał
	call	J0b54		; wrmem_i (J0b54) - zapisz całą zawartość bloku z RAM
	jr	nz,J0b2c	;
	xor	a		; A = 0 (zapis zakończony sukcesem)
J0b2c:	push	af		; Zachowaj kod wyniku
	call	J0b46		; Zamknij kanał pliku (komenda $01)
	jr	z,J0b35		; Jeśli zamknięcie się powiodło, użyj wyniku zapisu
	pop	hl		; Błąd przy zamykaniu ma priorytet
	jr	J0b36		;
;
J0b35:	pop	af		; Odzyskaj wynik zapisu
J0b36:	or	a		; Zapisz wynik do reg_a i przetłumacz znane kody w J0421
	call	J0421		;
	pop	af		; Oczyść stos z parametrów
	pop	bc		;
	pop	de		;
	pop	hl		;
	ret			;
;
; ----------------------------------------------------------------------------
; J0b3f / J0b42 / J0b46 / J0b48 / J0b4e - Funkcje pomocnicze obsługi kanału
; plikowego (OPEN/CLOSE) dla savep_i i loadp_i:
;   J0b3f : OPEN do zapisu (komenda $00, DE = $0201 -> tryb 2, dł. rek. 1)
;   J0b42 : OPEN do odczytu (komenda $00, DE = $0101 -> tryb 1, dł. rek. 1)
;   J0b46 : CLOSE kanału ($212E) (komenda $01)
;   J0b4e : Wysyła komendę A z parametrem channel ($212E) i czeka na odpowiedź (J0e7e)
; ----------------------------------------------------------------------------
J0b3f:	ld	de,$0201	; Tryb 2 (Output), flaga rekordu 1
J0b42:	ld	a,$00		; Komenda $00 = OPEN
	jr	J0b48		;
;
J0b46:	ld	a,$01		; Komenda $01 = CLOSE
J0b48:	ld	($2100),a	; command ($2100)
	ld	a,($212E)	; channel ($212E)
J0b4e:	call	J0364		; putcom_i (J0364)
	jp	J0e7e		; Odbierz odpowiedź stacji
;
; ----------------------------------------------------------------------------
; J0b54 (wrmem_i) - Zapisuje blok pamięci ZX Spectrum do otwartego kanału
; w porcjach po maksymalnie 256 bajtów.
; Wejście:
;   prolen ($2145)  : liczba bajtów pozostała do zapisania
;   prostr ($2147)  : bieżący adres źródłowy w pamięci Spectrum
;   channel ($212E) : numer otwartego kanału
; Wyjście:
;   Z = 1, C = 0 : zapisano wszystkie bajty poprawnie
;   Z = 0 lub C = 1 : błąd transmisji lub błąd zgłoszony przez stację
; ----------------------------------------------------------------------------
J0b54:	push	bc		; wrmem_i (J0b54)
	push	de		;
	push	hl		;
J0b57:	ld	hl,($2145)	; rec_len ($2145) - pozostała liczba bajtów
	ld	bc,$0100	; Rozmiar porcji = 256 bajtów
	or	a		;
	sbc	hl,bc		; Czy zostało >= 256 bajtów?
	jr	nc,J0b6e	; Tak -> zapisz 256 bajtów, pozostało HL
	ld	hl,($2145)	; Mniej niż 256 bajtów: sprawdź czy == 0
	ld	a,h		;
	or	l		;
	jr	z,J0ba2		; 0 bajtów -> wszystko wysłane, wyjście OK
	ld	c,l		; Ostatnia porcja o długości L (1..255)
	ld	b,h		;
	ld	hl,$0000	; Po tej porcji zostanie 0 bajtów
J0b6e:	ld	($2145),hl	; rec_len ($2145) - zapisz pozostałą długość
	ld	de,$2000	; bufdat ($2000) - skopiuj porcję do bufora interfejsu
	ld	hl,($2147)	; rec_addr ($2147)
	push	bc		;
	ldir			;
	ld	($2147),hl	; rec_addr ($2147) - przesuń wskaźnik w RAM
	pop	bc		;
	ld	a,c		; A = długość porcji (0 dla 256 bajtów!)
	push	bc		;
	call	J0395		; putdat_i (J0395) - wyślij porcję do stacji
	pop	de		; DE = długość porcji
	jr	nz,J0b9f	; Błąd transmisji -> C = 1
	ld	a,($212E)	; channel ($212E) -> B = kanał, C = 0
	ld	b,a		;
	ld	c,$00		;
	ld	a,$0F		; Komenda $0F = zapisz DE bajtów na kanał B
	ld	($2100),a	; command ($2100)
	call	J0364		; putcom_i (J0364)
	jr	nz,J0b9f	;
	call	J0e7e		; Czekaj na potwierdzenie ze stacji
	jr	c,J0b9f		; Niepoprawna odpowiedź -> C = 1
	jr	nz,J0ba3	; Błąd po stronie stacji (A != 0) -> powrót z NZ
	jr	J0b57		; Kolejna porcja
;
J0b9f:	scf			; Wyjście z Carry = 1 (błąd)
	jr	J0ba4		;
;
J0ba2:	xor	a		; A = 0, Z = 1, C = 0 (sukces)
J0ba3:	or	a		; Ustaw Z wg A (C = 0)
J0ba4:	pop	hl		;
	pop	de		;
	pop	bc		;
	ret			;
;
; ----------------------------------------------------------------------------
; J0ba8 (kod $1C w D00c5) - Parser składni rozkazu LOAD * "nazwa" [...].
; Po nazwie pliku analizuje opcjonalny typ wczytywania i zapisuje w file_type ($2133):
;   - koniec instrukcji (CR / ':') -> kod znaku (0.. -> program BASIC)
;   - CODE ($AF):
;       * bez parametrów          -> file_type = $15 (adres z nagłówka, brak limitu dł.)
;       * CODE adres              -> file_type = $02 (nowy adres ładowania)
;       * CODE adres, długość     -> file_type = $16 (nowy adres i długość)
;   - SCREEN$ ($AA)               -> file_type = $03 (adres $4000, dł. $1B00)
;   - DATA ($E4) tablica()        -> file_type = $04 (tmp_1 = 1 lub 2; tmp_4 = $80 jeśli istniała)
; ----------------------------------------------------------------------------
J0ba8:	call	J0223		; Parsuj nazwę pliku (string)
	jr	nz,J0bc4	; Jeśli nie string -> błąd składni
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	a,(hl)		;
	ld	($2133),a	; file_type ($2133)
	call	J0265		; Czy koniec instrukcji (CR lub ':')?
	ret	z		; Tak -> wczytanie programu BASIC
	cp	$AF		; Token CODE ($AF)?
	jr	z,J0bc7		;
	cp	$AA		; Token SCREEN$ ($AA)?
	jr	z,J0bf4		;
	cp	$E4		; Token DATA ($E4)?
	jr	z,J0bfd		;
J0bc4:	jp	J046a		; Nierozpoznany parametr -> błąd składni
;
J0bc7:	call	J031d		; cbas_i (J031d) - wariant CODE
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	call	J0265		; Czy koniec instrukcji zaraz po CODE?
	jr	z,J0be2		; Tak -> CODE bez parametrów ($15)
	call	J0223		; Parsuj 1. parametr liczbowy (adres)
	jr	z,J0bc4		; Jeśli string -> błąd
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	a,(hl)		;
	cp	$2C		; Czy po adresie jest przecinek ',' ($2C)?
	jr	z,J0be6		; Tak -> parsuj także długość
	ld	a,$02		; CODE adres -> file_type = $02
	jr	J0c35		;
;
J0be2:	ld	a,$15		; CODE (bez parametrów) -> file_type = $15
	jr	J0c35		;
;
J0be6:	call	J031d		; cbas_i (J031d)
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	call	J0223		; Parsuj 2. parametr liczbowy (długość)
	jr	z,J0bc4		; Jeśli string -> błąd
	ld	a,$16		; CODE adres, długość -> file_type = $16
	jr	J0c35		;
;
J0bf4:	call	J031d		; cbas_i (J031d) - wariant SCREEN$
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	ld	a,$03		; SCREEN$ -> file_type = $03
	jr	J0c35		;
;
J0bfd:	call	J031d		; cbas_i (J031d) - wariant DATA tablica()
	defw	$0020		; COLLECT_NEXT_CHARACTER ($0020)
;
	call	J0645		; LOOK-VARS ($28B2) - sprawdź czy tablica już istnieje w VARS
	ld	($214E),hl	; file_len ($214E) - zapamiętaj adres starej tablicy (do usunięcia przy LOAD)
	ld	a,$00		; tmp_4 = 0 jeśli nowa tablica, $80 jeśli już istniała
	jr	c,J0c0e		;
	ld	a,$80		;
J0c0e:	ld	($2139),a	; tmp_4 ($2139)
	ld	a,c		; Zapisz bajt nazwy/typu z LOOK-VARS z ustawionym bitem 7 do tmp_2
	set	7,a		;
	ld	($2136),a	; tmp_2 ($2136)
	and	$60		; Bity 6-5: %00 = tablica liczbowa, %10 ($40) = tablica znakowa
	jr	z,J0c26		;
	cp	$40		;
	jr	z,J0c22		;
	pop	af		; Zły typ zmiennej -> zrzuć powrót i błąd składni
	jr	J0bc4		;
;
J0c22:	ld	a,$02		; Tablica znakowa -> typ pliku = 2
	jr	J0c28		;
;
J0c26:	ld	a,$01		; Tablica liczbowa -> typ pliku = 1
J0c28:	ld	($2134),a	; tmp_1 ($2134)
	ld	hl,($5C5D)	; CH_ADD ($5C5D) - pomiń nawiasy '()' po nazwie
	inc	hl		;
	inc	hl		;
	ld	($5C5D),hl	; CH_ADD ($5C5D)
	ld	a,$04		; file_type = $04 (DATA)
J0c35:	ld	($2133),a	; file_type ($2133)
	ret			;
;
; ----------------------------------------------------------------------------
; Procedura wykonawcza rozkazu LOAD * (adres #0C39 z tablicy D026b).
; Konwertuje file_type ($2133) na zmienne file_typ ($214D), file_len ($214E),
; file_start ($2150), pobiera nazwę pliku do bufdat (J0668) i wywołuje loadp_i (J0cc1).
; ----------------------------------------------------------------------------
	ld	hl,J06df	; Adres powrotu: return_proc ($213D) (bez interact_i)
	ex	(sp),hl		;
	ld	a,($2133)	; file_type ($2133)
	cp	$04		; DATA?
	jr	z,J0c9c		;
	cp	$03		; SCREEN$?
	jr	z,J0c8e		;
	cp	$16		; CODE adr, dł?
	jr	z,J0c7e		;
	cp	$15		; CODE (bez parametrów)?
	jr	z,J0c70		;
	cp	$02		; CODE adr?
	jr	z,J0c58		;
J0c54:	ld	a,$00		; Program BASIC (file_typ = 0) - używane też przez MERGE *!
	jr	J0c68		;
;
J0c58:	call	J024b		; CODE adr: pobierz adres ładowania (FIND_INT2 -> BC)
	ld	($2150),bc	; file_start ($2150)
	ld	bc,$0000	; Długość = 0 (weź z nagłówka pliku)
	ld	($214E),bc	; file_len ($214E)
J0c66:	ld	a,$03		; file_typ = 3 (CODE / SCREEN$)
J0c68:	ld	($214D),a	; file_typ ($214D)
	call	J0668		; Pobierz nazwę pliku do bufdat ($2000)
	jr	J0cc1		; loadp_i (J0cc1)
;
J0c70:	ld	hl,$FFFF	; CODE bez parametrów: file_len = $FFFF (brak ograniczenia),
	ld	($214E),hl	; file_len ($214E)
	ld	hl,$0000	; file_start = 0 (użyj adresu z nagłówka na dysku)
	ld	($2150),hl	; file_start ($2150)
	jr	J0c66		;
;
J0c7e:	call	J024b		; CODE adr, dł: najpierw zdejmij ze stosu długość (BC)
	ld	($214E),bc	; file_len ($214E)
	call	J024b		; Następnie zdejmij adres startowy (BC)
	ld	($2150),bc	; file_start ($2150)
	jr	J0c66		;
;
J0c8e:	ld	hl,$1B00	; SCREEN$: długość = $1B00 (6912 B), start = $4000
	ld	($214E),hl	; file_len ($214E)
	ld	hl,$4000	;
	ld	($2150),hl	; file_start ($2150)
	jr	J0c66		;
;
J0c9c:	ld	a,($2134)	; DATA: file_typ = 1 (liczby) lub 2 (znaki)
	ld	($214D),a	; file_typ ($214D)
	call	J0668		; Pobierz nazwę pliku do bufdat ($2000)
	jr	J0cc1		; loadp_i (J0cc1)
;
; ----------------------------------------------------------------------------
; Procedura wykonawcza rozkazu MERGE * "nazwa" (adres #0CA7 z tablicy D026b).
; Ustawia tmp_3 ($2138) = $80 (sygnalizuje tryb MERGE dla J0e01, który
; zaalokuje obszar roboczy zamiast kasować istniejący program BASIC),
; wywołuje wczytywanie programu BASIC (J0c54 -> loadp_i), a po udanym odczycie
; wywołuje standardową procedurę MERGE ($08CE) w ROM ZX Spectrum.
; ----------------------------------------------------------------------------
	ld	a,$80		; tmp_3 = $80 -> tryb MERGE
	ld	($2138),a	; tmp_3 ($2138)
	ld	hl,J06df	; Powrót przez return_proc ($213D)
	ex	(sp),hl		;
	call	J0c54		; Wczytaj plik BASIC do obszaru roboczego (adres w ch_add_tmp)
	ld	a,($2102)	; reg_a ($2102) - sprawdź czy wystąpił błąd odczytu
	or	a		;
	ret	nz		; Błąd -> nie wykonuj MERGE, wróć do obsługi błędu
	ld	hl,($213F)	; ch_add_tmp ($213F) - adres wczytanego programu w workspace
	call	J031d		; cbas_i (J031d)
	defw	$08ce		; MERGE ($08ce) - scal programy BASIC
;
	ret			;
;
; ----------------------------------------------------------------------------
; J0cc1 (loadp_i) - Wczytuje plik z dysku FDD3000 do pamięci ZX Spectrum.
; Wejście:
;   bufdat ($2000) : nazwa pliku zakończona $00
;   B : długość nazwy pliku + 1 (z J0668, dla putdat_i)
;   file_typ ($214D)   : oczekiwany typ pliku (0=BASIC, 1=num[], 2=chr$[], 3=CODE)
;   file_len ($214E)   : dla CODE maks. długość (lub 0/$FFFF); dla DATA adres starej zmiennej
;   file_start ($2150) : dla CODE adres ładowania (lub 0 = z nagłówka pliku)
; Działanie:
;   1. Przydziela kanał (komenda $12), wysyła nazwę i otwiera plik do odczytu (J0b42).
;   2. Odczytuje 1. bajt nagłówka (typ pliku) i porównuje z file_typ ($214D).
;      W razie niezgodności zwraca kod błędu $4B ("Wrong data type").
;   3. Odczytuje resztę nagłówka (6 B dla BASIC lub 4 B dla pozostałych typów).
;   4. Dla BASIC: wywołuje J0e01 (przygotowanie pamięci/MERGE).
;      Dla DATA: usuwa starą tablicę (J0632 jeśli tmp_4 != 0) i alokuje nową (J081f).
;      Dla CODE: ustala docelową długość i adres ładowania.
;   5. Wczytuje dane przez rdmem_i (J0dbf), zamyka kanał (J0b46) i tłumaczy wynik (J0421).
; ----------------------------------------------------------------------------
J0cc1:	ld	ix,$214D	; loadp_i (J0cc1) -> IX wskazuje na file_typ ($214D)
	ld	a,$12		; Komenda $12 = przydzielenie kanału
	ld	($2100),a	; command ($2100)
	call	J0b4e		;
	jp	nz,J0d91	; Błąd -> wyjdź przez J0421
	ld	a,($2104)	; reg_b ($2104) - przydzielony kanał
	ld	($212E),a	; channel ($212E)
	ld	a,b		; B = długość nazwy + 1
	call	J0395		; putdat_i (J0395) - wyślij nazwę pliku
	ld	de,$0101	; Otwórz plik do odczytu (tryb 1 = Input)
	call	J0b42		;
	jp	nz,J0d91	;
	ld	de,$0001	; Odczytaj 1 bajt: typ pliku z nagłówka na dysku
	call	J0d94		; getrec_i (J0d94)
	jp	nz,J0d84	;
	ld	a,(hl)		; A = typ pliku z dysku (bufdat[0])
	cp	(ix+$00)	; Porównaj z oczekiwanym file_typ ($214D)
	jr	nz,J0cfa	; Niezgodny typ -> błąd $4B
	cp	$00		; BASIC (0)?
	jr	z,J0cff		; Tak -> do odczytania jeszcze 6 bajtów nagłówka
	cp	$04		; Typy 1..3?
	jr	c,J0d04		; Tak -> do odczytania jeszcze 4 bajty nagłówka
J0cfa:	ld	a,$4B		; Kod błędu $4B = "Wrong data type"
	jp	J0d84		; Zamknij kanał i wyjdź z błędem
;
J0cff:	ld	de,$0006	; BASIC: 6 bajtów (linia, dł. całkowita, dł. programu)
	jr	J0d07		;
;
J0d04:	ld	de,$0004	; Inne: 4 bajty (długość, adres)
J0d07:	ld	a,e		;
	ld	($212D),a	; header_len ($212D)
	call	J0d94		; getrec_i (J0d94) - odczytaj resztę nagłówka do bufdat ($2000)
	jr	nz,J0d84	;
	ld	a,(ix+$00)	; Rozgałęzienie wg file_typ ($214D)
	cp	$00		; BASIC?
	jr	z,J0d21		;
	cp	$03		; CODE / SCREEN$?
	jr	z,J0d59		;
	jr	c,J0d3b		; 1 lub 2 -> DATA (tablica)
	ld	a,$4B		;
	jr	J0d84		;
;
J0d21:	push	ix		; BASIC: skopiuj 6 bajtów nagłówka z bufdat ($2000) do $214E..$2153
	pop	de		;
	inc	de		;
	ld	bc,$0006	;
	ldir			;
	call	J0e01		; Przygotuj pamięć na program BASIC (lub workspace dla MERGE)
	or	a		; Czy brak pamięci ($FF)?
	jr	nz,J0d84	; Tak -> zamknij kanał i wyjdź
	ld	l,(ix+$03)	; rec_len = całkowita długość programu + VARS
	ld	h,(ix+$04)	;
	ld	($2145),hl	; rec_len ($2145)
	jr	J0d81		; Przejdź do rdmem_i
;
J0d3b:	ld	hl,($214E)	; DATA: sprawdź czy istniała stara tablica (tmp_4 != 0)
	ld	a,($2139)	; tmp_4 ($2139)
	or	a		;
	call	nz,J0632	; Jeśli istniała -> usuń ją z VARS (RECLAIM_2)
	ld	hl,($2000)	; bufdat[0..1] = całkowita długość danych tablicy (z 2B nagłówkiem dł.)
	ld	($2145),hl	; rec_len ($2145)
	ld	c,l		; MAKE_ROOM doda +3 bajty (nazwa + 2B długości),
	ld	b,h		; a w pliku są już 2B długości, więc odejmujemy 2 (dec bc; dec bc)
	dec	bc		;
	dec	bc		;
	call	J081f		; Zarezerwuj miejsce w VARS przed E_LINE
	ld	a,($2136)	; tmp_2 ($2136) - zapisz 1-bajtowy nagłówek nazwy tablicy
	ld	(hl),a		;
	inc	hl		; HL wskazuje na miejsce na 2B długości + dane tablicy
	jr	J0d7e		;
;
J0d59:	ld	e,(ix+$01)	; CODE / SCREEN$: DE = żądana długość (file_len)
	ld	d,(ix+$02)	;
	ld	hl,($2000)	; HL = długość z nagłówka pliku
	ld	($2145),hl	; Domyślnie wczytaj długość z nagłówka
	ld	a,e		; Jeśli file_len == 0 -> wczytaj długość z nagłówka
	or	d		;
	jr	z,J0d71		;
	sbc	hl,de		; Jeśli file_len < długość_z_nagłówka -> ogranicz do file_len
	jr	c,J0d71		;
	ld	($2145),de	; rec_len ($2145)
J0d71:	ld	l,(ix+$03)	; HL = żądany adres startowy (file_start)
	ld	h,(ix+$04)	;
	ld	a,l		; Jeśli file_start == 0 -> użyj adresu z nagłówka pliku (bufdat+2)
	or	h		;
	jr	nz,J0d7e	;
	ld	hl,($2002)	; bufdat_2 ($2002)
J0d7e:	ld	($2147),hl	; rec_addr ($2147) - docelowy adres w pamięci ZX Spectrum
J0d81:	call	J0dbf		; rdmem_i (J0dbf) - wczytaj cały blok danych
J0d84:	push	af		; Zachowaj kod wyniku/błędu
	call	J0b46		; Zamknij kanał (komenda $01)
	jr	nz,J0d90	; Jeśli błąd zamykania -> użyj kodu błędu z zamykania
	pop	af		;
	ld	($2102),a	; reg_a ($2102)
	jr	J0d91		;
;
J0d90:	pop	hl		; Odrzuć poprzedni kod wyniku
J0d91:	jp	J0421		; Zapisz wynik w reg_a i ustaw komunikat błędu jeśli $4B/$81
;
; ----------------------------------------------------------------------------
; J0d94 (getrec_i) - Odczytuje pojedynczy rekord / blok bajtów z otwartego
; kanału ($212E) do bufora bufdat ($2000) przez komendę $10.
; Wejście:
;   DE : żądana liczba bajtów do odczytania
;   C  : tryb odczytu (np. $FF = do końca linii/rekordu w INPUT * sekwencyjnym)
;   channel ($212E) : numer kanału
; Wyjście:
;   Carry = 0 : odebrano odpowiedź $80
;     - A (i flaga Z) = kod statusu z reg_a ($2102) (0 = OK, $48 = EOF/koniec?)
;     - BC = faktyczna liczba odebranych bajtów (z reg_de $2105)
;     - HL = $2000 (bufdat)
;   Carry = 1 : błąd transmisji lub odpowiedź inna niż $80
; ----------------------------------------------------------------------------
J0d94:	push	de		; getrec_i (J0d94)
	ld	a,($212E)	; channel ($212E) -> B = kanał
	ld	b,a		;
	ld	a,$10		; Komenda $10 = odczyt danych z kanału
	ld	($2100),a	; command ($2100)
	call	J0364		; putcom_i (J0364)
	jr	nz,J0dbc	; Błąd wysyłania -> Carry = 1
J0da3:	call	J03ac		; getheader_i (J03ac) - odbieraj bloki (dane $D0, potem $C0)
	jr	nc,J0da3	; Jeśli przyszedł blok danych ($D0), czekaj jeszcze na końcowy $C0
	ld	a,($2100)	; command ($2100) - musi być $80
	cp	$80		;
	jr	nz,J0dbc	;
	ld	a,($2102)	; reg_a ($2102) - status odczytu
	ld	bc,($2105)	; reg_de ($2105) - liczba odczytanych bajtów
	ld	hl,$2000	; bufdat ($2000)
	or	a		; Wyzeruj Carry i ustaw Z wg A
	pop	de		;
	ret			;
;
J0dbc:	scf			; Błąd -> Carry = 1
	pop	de		;
	ret			;
;
; ----------------------------------------------------------------------------
; J0dbf (rdmem_i) - Odczytuje z otwartego kanału blok o długości prolen ($2145)
; bajtów pod adres prostr ($2147) w pamięci ZX Spectrum w porcjach po maks. 256 B.
; Akceptuje status 0 lub $48 (EOF/częściowy odczyt).
; Wyjście:
;   Z = 1, A = 0 : cały blok wczytany poprawnie
;   Z = 0 lub C = 1 : błąd odczytu ze stacji
; ----------------------------------------------------------------------------
J0dbf:	push	bc		; rdmem_i (J0dbf)
	push	de		;
	push	hl		;
J0dc2:	ld	hl,($2145)	; rec_len ($2145) - pozostała liczba bajtów
	ld	de,$0100	; Maksymalny rozmiar jednej porcji = 256 bajtów
	or	a		;
	sbc	hl,de		; Czy zostało >= 256 bajtów?
	jr	nc,J0dd8	; Tak -> żądaj DE=$0100, zostało HL
	ld	hl,($2145)	; Mniej niż 256: sprawdź czy 0
	ld	a,l		;
	or	h		;
	jr	z,J0df8		; 0 -> wszystko wczytane, wyjście OK
	ex	de,hl		; DE = pozostała długość (1..255)
	ld	hl,$0000	; Po tym odczycie zostanie 0
J0dd8:	ld	($2145),hl	; rec_len ($2145)
	call	J0d94		; getrec_i (J0d94) - odczytaj DE bajtów do bufdat ($2000)
	jr	c,J0dfd		; Błąd transmisji (C=1) -> przerwij
	jr	z,J0de6		; Status 0 -> kopiuj
	cp	$48		; Status $48 (np. koniec pliku/rekordu)?
	jr	nz,J0dfc	; Inny błąd -> wyjdź z błędem
J0de6:	push	af		; Zachowaj status (0 lub $48)
	ld	a,b		; Czy odebrano 0 bajtów?
	or	c		;
	jr	z,J0dfb		; Tak -> zakończ pętlę (zwróć status z A)
	ld	de,($2147)	; rec_addr ($2147) - skopiuj BC bajtów z bufdat do RAM
	ldir			;
	ld	($2147),de	; rec_addr ($2147) - uaktualnij docelowy wskaźnik
	pop	af		;
	jr	J0dc2		; Następna porcja
;
J0df8:	xor	a		; A = 0, Z = 1, C = 0
	jr	J0dfd		;
;
J0dfb:	pop	af		;
J0dfc:	or	a		; Ustaw flagi wg A (C = 0)
J0dfd:	pop	hl		;
	pop	de		;
	pop	bc		;
	ret			;
;
; ----------------------------------------------------------------------------
; J0e01 - Przygotowuje pamięć ZX Spectrum na wczytanie programu BASIC:
;   - Gdy tmp_3 ($2138) == 0 (zwykły LOAD):
;       1. Zwalnia dotychczasowy program i zmienne (RECLAIM_1 $19E5: PROG..E_LINE-1).
;       2. Sprawdza czy wystarczy wolnej pamięci (STKEND + długość + $50 < SP).
;          Jeśli zabraknie pamięci, zwraca A = $FF.
;       3. Wywołuje POINTERS ($1664), przesuwa obszar roboczy i edytor (lddr),
;          ustawia VARS ($5C4B), NEWPPC ($5C42), NSPPC ($5C44) oraz
;          prostr ($2147) = PROG ($5C53).
;   - Gdy tmp_3 ($2138) != 0 (MERGE):
;       1. Alokuje (długość + 1) bajtów w przestrzeni roboczej przez
;          ALLOC_BC_WORKSPACE ($0030).
;       2. Zapisuje znacznik końca $80, ustawia prostr ($2147) i ch_add_tmp ($213F)
;          na początek tego obszaru i zeruje tmp_3 ($2138).
; ----------------------------------------------------------------------------
J0e01:	ld	a,($2138)	; tmp_3 ($2138)
	or	a		; Tryb LOAD (0) czy MERGE (!= 0)?
	jr	nz,J0e64	; MERGE -> J0e64
	push	ix		; Zachowaj IX ($214D) - POINTERS/RECLAIM mogą go używać
	ld	de,($5C53)	; PROG ($5C53)
	ld	hl,($5C59)	; E_LINE ($5C59)
	dec	hl		;
	ld	c,(ix+$03)	; BC = całkowita długość wczytywanego programu (file_start+1? -> $2150)
	ld	b,(ix+$04)	;
	push	bc		;
	call	J031d		; cbas_i (J031d)
	defw	$19E5		; RECLAIM_1 ($19E5) - usuń obecny program i zmienne
;
	pop	bc		; Odzyskaj długość wczytywanego programu
	push	hl		; Zachowaj adres PROG zwrócony przez RECLAIM_1
	ld	hl,($5C65)	; STKEND ($5C65) - sprawdź czy zmieści się przed stosem SP
	add	hl,bc		;
	ld	de,$0050	; Margines bezpieczeństwa 80 bajtów dla stosu
	add	hl,de		;
	jr	c,J0e60		; Przepełnienie powyżej $FFFF -> brak pamięci
	sbc	hl,sp		;
	jr	nc,J0e60	; Za blisko SP -> brak pamięci
	pop	hl		; HL = PROG
	call	J031d		; cbas_i (J031d)
	defw	$1664		; POINTERS ($1664) - przesuń wskaźniki VARS..STKEND o BC bajtów
;
	ld	hl,($5C65)	; STKEND ($5C65) - przesuń zawartość pamięci roboczej w górę
	ex	de,hl		;
	lddr			;
	inc	hl		; HL = PROG (początek nowego programu)
	ld	c,(ix+$05)	; Dodaj długość części programowej (VARS - PROG z $2152)
	ld	b,(ix+$06)	;
	add	hl,bc		;
	ld	($5C4B),hl	; VARS ($5C4B) - ustaw nowy wskaźnik obszaru zmiennych
	ld	l,(ix+$01)	; Odczytaj numer linii autostartu z nagłówka ($214E)
	ld	h,(ix+$02)	;
	ld	($5C42),hl	; NEWPPC ($5C42)
	ld	a,h		; Jeśli NEWPPC != 0, ustaw NSPPC = 0 (uruchom program);
	or	l		; jeśli NEWPPC == 0, ustaw NSPPC = $FF (bez autostartu)
	ld	a,$00		;
	jr	nz,J0e54	;
	dec	a		; A = $FF
J0e54:	ld	($5C44),a	; NSPPC ($5C44)
	ld	hl,($5C53)	; PROG ($5C53)
	ld	($2147),hl	; rec_addr ($2147) - docelowy adres odczytu dla rdmem_i
	pop	hl		; (zdejmuje zachowane IX; uwaga: IX odtwarzane przy ponownym użyciu? Nie, tu HL!)
	xor	a		; A = 0 (sukces)
	ret			;
;
J0e60:	ld	a,$FF		; Brak pamięci ($FF)
	pop	hl		;
	ret			;
;
J0e64:	ld	c,(ix+$03)	; MERGE: alokuj (długość + 1) bajtów w przestrzeni roboczej
	ld	b,(ix+$04)	;
	inc	bc		; +1 na końcowy znacznik $80
	call	J031d		; cbas_i (J031d)
	defw	$0030		; ALLOC_BC_WORKSPACE ($0030) - zwraca DE=początek, HL=koniec
;
	ld	(hl),$80	; Znacznik końca programu BASIC ($80) na końcu bloku
	ex	de,hl		; HL = początek zaalokowanego bufora
	ld	($2147),hl	; rec_addr ($2147) - docelowy adres dla rdmem_i
	ld	($213F),hl	; ch_add_tmp ($213F) - adres dla późniejszego wywołania MERGE ($08CE)
	xor	a		; Wyzeruj flagę trybu MERGE
	ld	($2138),a	; tmp_3 ($2138)
	ret			;
;
; ----------------------------------------------------------------------------
; J0e7e - Oczekuje na blok odpowiedzi komendy ($C0) o kodzie $80 ze stacji,
; kontrolując jednocześnie klawisz BREAK (J0412).
; Wyjście:
;   Carry = 0 : odebrano blok $C0/$80; A = reg_a ($2102), Z ustawione wg A (Z=1 -> OK)
;   Carry = 1 : odebrano blok innego typu niż $C0 lub kod inny niż $80
;   W przypadku wciśnięcia BREAK skacze do J046c (błąd $14).
; ----------------------------------------------------------------------------
J0e7e:	call	J04d6		; getblock_i (J04d6)
	call	J0412		; Sprawdź klawisz BREAK
	jp	nc,J046c	; BREAK wciśnięty -> przerwij błędem $14
	jr	nz,J0e7e	; Błąd sumy/odbioru -> ponów
	ld	a,($212F)	; block_type ($212F)
	cp	$C0		; Czy to blok komendy ($C0)?
	jr	nz,J0e9c	; Nie -> Carry = 1
	ld	a,($2100)	; command ($2100)
	cp	$80		; Czy kod odpowiedzi to $80 (wynik operacji)?
	jr	nz,J0e9c	; Nie -> Carry = 1
	ld	a,($2102)	; reg_a ($2102) - pobierz kod statusu
	or	a		; Z = 1 jeśli A == 0, C = 0
	ret			;
;
J0e9c:	scf			; Błąd ramki odpowiedzi -> Carry = 1
	ret			;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu FORMAT * "nazwa" [TO "cel"] [D] (adres #0E9E z D026b).
;   - Jeśli tmp_4 ($2139) != 0 (podano 'TO "cel"'): zapisuje flagę 'D' z tmp_1
;     w reg_a ($2102) i wywołuje J0943 z komendą $11 (wysyła oba stringi).
;   - Jeśli tmp_4 == 0 (jeden parametr): pobiera nazwę do bufdat, wysyła ją
;     i przesyła komendę $15 (z A = tmp_1 z J0725? uwaga: putcom_i bierze A=$15).
; ----------------------------------------------------------------------------
	ld	a,($2139)	; tmp_4 ($2139) - czy była klauzula TO?
	or	a		;
	jr	z,J0eaf		; Brak TO -> jeden parametr (komenda $15)
	ld	a,($2134)	; tmp_1 ($2134) - opcja 'D' (0 lub 1)
	ld	($2102),a	; reg_a ($2102)
	ld	a,$11		; Komenda $11 = FORMAT ... TO ...
	jp	J0943		; Wyślij oba stringi i komendę $11
;
J0eaf:	call	J0668		; Pobierz pierwszy (jedyny) string do bufdat ($2000)
	call	J0395		; putdat_i (J0395)
	ld	a,$15		; Komenda $15 = FORMAT * "nazwa"
	jp	J0725		;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu ATTR * "nazwa" P|U|V|I (adres #0EBA z D026b).
; Zamienia literę atrybutu z tmp_2 ($2136) na kod liczbowy w rejestrze A:
;   'P' ($50) -> 1 (Protect)
;   'U' ($55) -> 0 (Unprotect)
;   'V' ($56) -> 2 (Visible)
;   'I' ($49) -> 3 (Invisible)
; Wysyła nazwę pliku z bufdat oraz komendę $14 z kodem atrybutu w A.
; ----------------------------------------------------------------------------
	ld	a,($2136)	; tmp_2 ($2136) - litera atrybutu
	ld	b,$01		; 'P' -> 1
	cp	$50		;
	jr	z,J0ed1		;
	ld	b,$00		; 'U' -> 0
	cp	$55		;
	jr	z,J0ed1		;
	ld	b,$02		; 'V' -> 2
	cp	$56		;
	jr	z,J0ed1		;
	ld	b,$03		; 'I' (lub domyślnie) -> 3
J0ed1:	push	bc		; Zachowaj kod atrybutu w B na stosie
	call	J0668		; Pobierz nazwę pliku do bufdat ($2000)
	call	J0395		; putdat_i (J0395)
	ld	a,$14		; Komenda $14 = ATTR *
	ld	($2100),a	; command ($2100)
	pop	af		; A = kod atrybutu (0..3)
	jp	J0364		; putcom_i (J0364)
;
; ----------------------------------------------------------------------------
; J0ee1 - Główna procedura startowa TOS-u (wywoływana z J05ef po przejściu
; przez detekcję Timex/128K w J0ff2 -> J05cd -> RST128k).
;   1. Zeruje całą pamięć RAM interfejsu ($2000-$23FF).
;   2. Inicjalizuje wektory return_proc ($213D = J06e3) i error_proc ($213B = J0082).
;   3. Ustawia biały kolor ramki (border 7), rejestr I = $3F i zeruje pamięć
;      RAM ZX Spectrum od $FFFF w dół do $4000.
;   4. Testuje obecność pamięci pod $FFFF (rozróżnia Spectrum 48K i 16K:
;      DE = $FFFF dla 48K lub $7FFF dla 16K).
;   5. Ustawia stos SP na RAMTOP - $A9 (DE + $FF57, tj. $FF56 lub $7F56).
;   6. Kopiuje fragment inicjalizujący z tsetup ($0FA5, dł. $4D = 77 B) pod
;      adres setup ($5CC6) w RAM Spectrum i wyłącza shadow ROM (J0604),
;      przekazując sterowanie do setup ($5CC6).
; ----------------------------------------------------------------------------
J0ee1:	ld	hl,$23FF	; ti_ram_end ($23FF) - wyzeruj RAM interfejsu $2000-$23FF
J0ee4:	ld	(hl),$00	;
	dec	hl		;
	ld	a,h		;
	cp	$1F		; Zatrzymaj się gdy H spadnie do $1F ($1FFF)
	jr	nz,J0ee4	;
	ld	hl,J06e3	; Ustaw domyślne wektory TOS
	ld	($213D),hl	; return_proc ($213D) = J06e3
	ld	hl,J0082	;
	ld	($213B),hl	; error_proc ($213B) = J0082
	ld	a,$07		; Biały border
	out	($FE),a		;
	ld	a,$3F		; Domyślna wartość rejestru przerwań I = $3F
	ld	i,a		;
	ld	hl,$FFFF	; Wyzeruj RAM Spectrum od $FFFF do $4000
J0f03:	ld	(hl),$00	;
	dec	hl		;
	cp	h		; A == $3F -> koniec na $3FFF
	jr	nz,J0f03	;
	ld	hl,$FFFF	; Test rozmiaru pamięci RAM (48K vs 16K)
	ld	a,$55		; Zapisz wzorzec $55 pod $FFFF
	ld	(hl),a		;
	cpl			; A = $AA
	xor	(hl)		; Jeśli jest RAM ($55), $AA ^ $55 = $FF
	inc	a		; $FF + 1 = 0 -> flaga Z = 1 (48K RAM!)
	jr	z,J0f16		;
	ld	h,$7F		; Brak RAM pod $FFFF -> 16K RAM, szczyt $7FFF
J0f16:	ex	de,hl		; DE = $FFFF (48K) lub $7FFF (16K)
	ld	hl,$FF57	; SP = DE - $A9 ($FF56 lub $7F56)
	add	hl,de		;
	ld	sp,hl		;
	push	de		; Przekaż RAMTOP do procedury setup (pop hl przed romcode)
	ld	de,setup	; Adres docelowy w RAM Spectrum ($5CC6)
	push	de		; Adres powrotu dla ti_ret_noei (J0604)
	ld	hl,tsetup	; Adres źródłowy w ROM
	ld	bc,$004d	; Długość bloku setup..romcode (77 bajtów)
	ldir			; Skopiuj kod do RAM
	pop	hl		; (wyrównanie stosu: adres setup zostaje pod push de? Nie,
	ex	(sp),hl		;  push de wrzuciło $5CC6, pop hl zdjęło $5CC6 -> teraz na stosie
				;  leży DE=RAMTOP; ex (sp),hl zamienia RAMTOP na setup ($5CC6),
				;  więc na stosie jest [RAMTOP, setup] -> J0604 wraca do setup!)
	jp	J0604		; ti_ret_noei (J0604) - wyłącz shadow ROM i skocz do setup ($5CC6)
;
; ----------------------------------------------------------------------------
; J0f2e - Druga faza startu (wywoływana z setup przez callTI po inicjalizacji
; zmiennych systemowych ZX Spectrum przez romcode).
; Wysyła do stacji FDD3000 komendę $17 (zapytanie o wersję TOS, maks. 255 prób).
; Jeśli stacja nie odpowie lub zgłosi błąd, przechodzi do J0f8a (czysty BASIC).
; Po odebraniu odpowiedzi z wersją w DE wpisuje dwie cyfry wersji do napisu
; copyright ($5D10 i $5D12, np. "V 1.2") i wraca do setup2 ($5CED) w RAM.
; ----------------------------------------------------------------------------
J0f2e:	ld	b,$FF		; Maksymalnie 255 prób nawiązania łączności ze stacją
	ld	a,$C0		; Blok komendy ($C0), długość 13 bajtów ($0D)
	ld	($212F),a	; block_type ($212F)
	ld	a,$0D		;
	ld	($2130),a	; block_len ($2130)
J0f3a:	ld	hl,$2100	; command ($2100)
	ld	(hl),$17	; Komenda $17 = inicjalizacja / pobranie wersji TOS
	call	J0495		; putlock_i (J0495)
	jr	z,J0f49		; Stacja odpowiedziała ACK -> odbierz nagłówek
	dec	b		;
	jr	z,J0f8a		; Brak odpowiedzi stacji -> uruchom zwykły BASIC (MAIN1)
	jr	J0f3a		;
;
J0f49:	call	J03ac		; getheader_i (J03ac) - odbierz wersję TOS (w DE)
	ld	a,($2102)	; reg_a ($2102)
	or	a		;
	jr	nz,J0f8a	; Błąd stacji -> zwykły BASIC
	ex	de,hl		; D = bajt wersji TOS (np. $01 dla V 1.2)
	ld	hl,$5D10	; Pozycja pierwszej cyfry wersji w napisie copyright (' ')
	ld	a,d		;
	rrd			; Zamień półbajty: młody półbajt ($20 -> 0) trafia do A[3:0],
				; starszy półbajt D pozostaje w A[7:4]
	add	a,$31		; Dodaj '1' ($31) -> pierwsza cyfra wersji (np. '1')
	ld	(hl),a		; Zapisz pod $5D10
	inc	hl		; Pomiń kropkę '.' ($5D11)
	inc	hl		; $5D12 = pozycja drugiej cyfry wersji
	ld	a,d		; Młodszy półbajt D
	and	$0F		;
	add	a,$B1		; Cyfra '1'+n z ustawionym bitem 7 ($80) — znacznik końca dla PO-MSG ($0C0A)!
	ld	(hl),a		; Zapisz pod $5D12
	ld	hl,setup2	; Wróć do setup2 ($5CED) w RAM Spectrum
	push	hl		;
	jp	J0604		; ti_ret_noei (J0604) - wyłącz shadow ROM i przejdź do setup2
;
; ----------------------------------------------------------------------------
; J0f6b - Trzecia faza startu (wywoływana z setup2 przez callTI po wyświetleniu
; banera powitalnego TIMEX TOS).
;   - Jeśli wciśnięto klawisz SPACE, pomija autostart i wchodzi do BASIC-u (J0f8a).
;   - W przeciwnym razie kopiuje nazwę 'START' (D05be) do bufdat ($2000)
;     i próbuje wczytać program BASIC 'START' przez loadp_i (J0cc1).
;   - Jeśli program 'START' został wczytany (reg_a == 0), czyści dolny ekran
;     (CLS_LOWER #0D6E) i uruchamia go (MAIN4 #1303 przez STMT-RET #1B76).
;   - Jeśli brak pliku START lub błąd -> uruchamia czysty BASIC (MAIN1 #12A9).
; ----------------------------------------------------------------------------
J0f6b:	ld	a,$7F		; Sprawdź klawisz SPACE (port $7FFE, bit 0)
	in	a,($FE)		;
	rra			;
	jr	nc,J0f8a	; SPACE wciśnięty -> pomiń autostart
	ld	hl,D05be	; D05be = "START",0
	ld	de,$2000	; bufdat ($2000)
	ld	bc,J0008	; Stała $0008 (długość kopiowania >= "START",0)
	ldir			;
	xor	a		; file_typ = 0 (program BASIC)
	ld	($214D),a	; file_typ ($214D)
	call	J0cc1		; loadp_i (J0cc1) - wczytaj "START"
	ld	a,($2102)	; reg_a ($2102)
	and	a		; Czy wczytano bez błędu?
	jr	z,J0f91		; Tak -> uruchom program START
J0f8a:	ld	hl,$12A9	; MAIN1 ($12A9) - wejście do edytora BASIC ZX Spectrum
	push	hl		;
	jp	J0603		; ti_ret (J0603) - wyłącz shadow ROM i skocz do MAIN1
;
J0f91:	call	J031d		; cbas_i (J031d)
	defw	$0d6e		; CLS_LOWER ($0d6e) - wyczyść dolną część ekranu
;
	ld	hl,$1303	; MAIN4 ($1303) - uruchomienie wczytanego programu BASIC (wg NEWPPC/NSPPC)
	push	hl		;
	set	7,(iy+$01)	; FLAGS bit 7 = 1 (tryb RUN)
	ld	(iy+$00),$FF	; ERR_NR = $FF (brak błędu)
	jp	J048e		; Skok przez STMT-RET ($1B76) do MAIN4 ($1303)

; ============================================================================
; Kod relokowany do RAM ZX Spectrum pod adres $5CC6 (za pomocą dyrektywy .phase).
; Wykonywany przy wyłączonym shadow ROM, dzięki czemu może bezpiecznie wywoływać
; procedury głównego ROM ZX Spectrum oraz przełączać z powrotem na shadow ROM.
; ============================================================================
        .phase $5cc6
tsetup:	equ	$$		; Adres źródłowy tego bloku w obrazie ROM ($0FA5)

; ----------------------------------------------------------------------------
; setup ($5CC6) - Kopiuje fragment procedury inicjalizacji RAM z głównego ROM
; ZX Spectrum ($1200, długość $A0 bajtów) do bufora romcode ($5D13), dopisuje
; na końcu instrukcję RET ($C9), zeruje bajt pod romcode+$28 (patch przerywający
; dalszą sekwencję startową Spectrum) i wywołuje ten kod, tworząc systemowe
; zmienne i kanały BASIC-u. Następnie przez callTI wchodzi do J0f2e w shadow ROM.
; ----------------------------------------------------------------------------
setup:	push	hl		; Zachowaj RAMTOP zdjęty ze stosu? (pop hl jest dalej po call)
	ld	de,romcode	; Cel: adres zaraz za napisem copyright ($5D13)
	ld	hl,$1200	; SETUP_RAM ($1200) w głównym ROM Spectrum
	ld	bc,$00a0	; 160 bajtów kodu inicjalizacji zmiennych systemowych
	ldir			;
	ex	de,hl		;
	ld	(hl),$C9	; Dopisz rozkaz RET ($C9) na końcu skopiowanego fragmentu
	xor	a		; Spatchuj bajt pod romcode+$28 zerem
	ld	(romcode+$28),a ;
	pop	hl		; Odzyskaj RAMTOP dla procedury w romcode
	call	romcode		; Zainicjalizuj zmienne systemowe ZX Spectrum (CHANS, PROG, VARS...)
	ld	hl,J0f2e	; Adres docelowy w shadow ROM (pobranie wersji TOS)

; ----------------------------------------------------------------------------
; callTI ($5CE0) - Wywołuje procedurę shadow ROM pod adresem w HL z RAM-u.
; Ustawia IY = 0 i wywołuje #0008 (J0008), co sprzętowo włącza shadow ROM
; bez uruchamiania parsera RST 8, po czym odtwarza IY i skacze do (HL).
; ----------------------------------------------------------------------------
callTI:	di			;
	push	iy		; Zachowaj IY ($5C3A)
	ld	iy,$0000	; IY = 0 sygnalizuje dla J0008 tylko przełączenie banku ROM
	call	J0008		; ti_on (J0008) - włącz sprzętowo shadow ROM i wróć tutaj
	pop	iy		; Przywróć IY ($5C3A)
	jp	(hl)		; Skocz pod docelowy adres w shadow ROM
;
; ----------------------------------------------------------------------------
; setup2 ($5CED) - Wyświetla komunikat powitalny copyright ("© 91 STAVI 128K  TOS Vx.y")
; za pomocą MESSAGE_PRINTING ($0C0A) z głównego ROM Spectrum i wraca do shadow
; ROM pod J0f6b w celu próby autostartu programu 'START'.
; Uwaga: adres $0C0A w głównym ROM ZX Spectrum liczbowo pokrywa się z J0c0a w M397,
; lecz przy wyłączonym shadow ROM wywołuje procedurę głównego ROM Spectrum.
; ----------------------------------------------------------------------------
setup2:
	xor	a		; A = 0 (indeks 0 komunikatu w tabeli wskazywanej przez DE)
	ld	de,copyright	; Adres komunikatu poprzedzonego bajtem $80
	call	$0c0a		; MESSAGE_PRINTING ($0c0a) w ROM ZX Spectrum
	ld	hl,J0f6b	; Kolejny etap startu: autostart programu 'START'
	jr	callTI		; Włącz shadow ROM i skocz do J0f6b
;
; ----------------------------------------------------------------------------
; copyright ($5CF9) - Komunikat powitalny w formacie PO-MSG ($0C0A):
;   $80 : znacznik końca komunikatu zerowego (przed tekstem)
;   $0D : ENTER
;   $7F : znak '©' w zestawie ZX Spectrum
;   Tekst kończy się znakiem z ustawionym bitem 7 (wpisywanym w J0f49 pod $5D12).
; ----------------------------------------------------------------------------
copyright:
	defb	$80,$0D,$7F			; Nagłówek PO-MSG + CR + '©'
	defb	' 91 STAVI 128K  TOS  . '	; Wersja uzupełniana w $5D10 i $5D12

romcode: 			; Bufor w RAM ($5D13) na tymczasową procedurę inicjalizacji
        .dephase

; ----------------------------------------------------------------------------
; J0ff2 ($0FF2-$0FFF) - Pierwszy etap po resecie (#0000), umieszczony w ostatnich
; 14 bajtach 4 KB shadow ROM.
;   1. Sprawdza obecność sprzętu Timex TC2048/2068 poprzez odczyt portu $FF
;      (na starcie w $0000 zapisano tam 0; na Timexie odczyt zwraca 0, podczas
;      gdy na standardowym ZX Spectrum 48/128 niepodłączony port daje wartość != 0).
;   2. Na Timexie zeruje poziomy rejestr MMU (port $F4 = 0).
;   3. Ustawia stos w RAM pod $7FFC i przekazuje sterowanie do J05cd.
; ----------------------------------------------------------------------------
J0ff2:	in	a,($FF)		; Odczytaj port $FF (0 = Timex po OUT ($FF),0)
	or	a		; Czy A == 0?
	jr	nz,J0ff9	; Nie (ZX Spectrum 48K/128K) -> pomiń port $F4
	out	($F4),a		; Tak (Timex) -> wyzeruj poziomy rejestr MMU ($F4)
J0ff9:	ld	hl,$7FFC	; Tymczasowy adres bazowy w RAM (tuż przed $7FFD)
	ld	sp,hl		; Ustaw SP = $7FFC
	jp	J05cd		; Przejdź do relokacji RST128k i detekcji ZX 128K