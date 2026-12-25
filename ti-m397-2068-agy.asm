; ============================================================================
; ROM interfejsu Timex M397 (TOS) dla komputera Timex Computer 2068 (TC2068)
; łączącego komputer ze stacją dysków FDD3 / FDD3000.
; ============================================================================
; Kompilacja: zasm -uw 2068_1_komentarze.asm
;
; ARCHITEKTURA SPRZĘTOWA I STRONICOWANIE (SHADOW ROM):
; - Pamięć ROM interfejsu ma rozmiar 4 KB (#0000-#0FFF) i jest odwzorowana
;   w przestrzeni adresowej dwukrotnie: #0000-#0FFF oraz #1000-#1FFF.
; - Shadow ROM załącza się automatycznie przy resecie (#0000) lub przy
;   pobraniu rozkazu spod adresu #0008 (RST 8 w BASIC-u lub celowe wywołanie
;   pod #0008 z rejestrem IY = 0).
; - Shadow ROM wyłącza się przez skok pod adres #0603 (EI; RET) lub #0604 (RET).
; - W odróżnieniu od wersji dla ZX Spectrum / TC2048, wywołania procedur
;   głównego ROM Timex 2068 (cbas_i) realizowane są przez instrukcję RST 10h
;   (#0010 -> J0305), po której następuje słowo defw z adresem procedury ROM.
; - Komunikacja ze stacją FDD3000 odbywa się przez port #EF za pomocą
;   4-bitowego protokołu równoległego z dwoma liniami uzgadniania (bity 6 i 7,
;   odpowiadające wariantowi BIT_SEND = $80).
;
; WYKORZYSTYWANE PROCEDURY GŁÓWNEGO ROM TIMEX 2068 (przez RST 10h -> J0305):
;   #0010 PRINT_CHAR            #12BB MAKE_ROOM           #1F23 FIND_INT2
;   #0020 GET_CHAR              #174D RECLAIM_1           #2009 BREAK_KEY
;   #0030 ALLOC_BC_WORKSPACE    #1750 RECLAIM_2           #2854 SCANNING
;   #007B LD_A(HL)              #1F1E FIND_INT1           #2C70 LOOK_VARS
;   #02B0 KEYBOARD              #1230 CHAN_OPEN           #2FAF STK_FETCH
; oraz punkty powrotu / inicjalizacji w głównym ROM TC2068:
;   #0001 RESET                 #0E2F edytor BASIC        #1354 SET_STK
;   #0713 MERGE (kontynuacja)   #0E55 wykonanie E_LINE    #1AB9 STMT_RET
;   #073F wydruk komunikatu     #0D55 inicjalizacja RAM   #1B4A STMT_NEXT
;
; MAPA DODATKOWEJ PAMIĘCI RAM INTERFEJSU (#2000-#23FF, 1 KB):
;   #2000-#20FF (bufdat)      : Bufor danych (256 bajtów)
;   #2100       (mod/command) : Numer operacji (komendy) TOS-u do wykonania
;   #2101-#210C               : Zawartości rejestrów procesora przy przesyłaniu
;                               komendy: #2101/#2102 AF, #2103/#2104 BC,
;                               #2105/#2106 DE, #2107/#2108 HL,
;                               #2109/#210A IX, #210B/#210C IY
;   #210D-#212C               : Tekst komunikatu błędu (32 bajty)
;   #212D       (header_len)  : Ilość bajtów nagłówka przy operacjach SAVE / LOAD
;   #212E       (chan)        : Numer kanału
;   #212F-#2131 (typ)         : Nagłówek przy komunikacji komputera ze stacją:
;                               #212F rodzaj bloku (#C0-komenda, #D0-bufor)
;                               #2130 długość przesyłanego bloku (0 = 256 B)
;                               #2131 znacznik poprawności (#B0-OK, #E0-błąd)
;   #2132       (counter)     : Ilość prób przesłania bloku (maks. 10)
;   #2133       (file_type)   : Typ zapisywanego lub odczytywanego pliku
;   #2134-#2139               : Obszar zmiennych roboczych (różne funkcje zależnie
;                               od polecenia): #2134 (tmp_1), #2136 (tmp_2),
;                               #2138 (tmp_3), #2139 (tmp_4)
;   #213A       (system_flags): Znaczniki stanu systemu:
;                               bit 0 - system wykona rozkaz RET przy RST 8
;                               bit 1 - analizowane polecenie jest poprawne
;                               bit 2 - trwa analiza składni (SCANNING #2854)
;                               bit 3 - podano długość/numer rekordu
;                               bit 4 - trwa wyszukiwanie zmiennej (LOOK_VARS)
;                               bit 5 - trwa pobieranie liczb ze stosu (FIND_INT)
;   #213B-#213C (fInit/err_p) : Wektor obsługi błędu gdy analizowany błąd nie jest
;                               rozkazem TOS-u (domyślnie J008f / #008F)
;   #213D-#213E (return_proc) : Wektor powrotu do BASIC-u po wykonaniu rozkazu
;                               TOS-u (domyślnie J06d2 / #06D2)
;   #213F-#2140 (ch_add_tmp)  : Początkowa wartość CH_ADD podczas analizy składni
;                               oraz tymczasowe przechowanie HL podczas CBAS
;   #2141-#2142 (cbas_de_tmp) : Chwilowe przechowanie wartości DE podczas CBAS
;   #2143-#2144               : Nieużywane
;   #2145-#2146 (prolen)      : Długość odczytywanego lub zapisywanego bloku
;   #2147-#2148 (prostr)      : Adres odczytywanego lub zapisywanego bloku
;   #2149-#214A (txt_addr)    : Adres zmiennej tekstowej w VARS BASIC-u
;   #214B-#214C (rec_num)     : Długość/numer rekordu (oraz adres w workspace MERGE)
;   #214D       (filetyp)     : Typ bloku z nagłówka (0=BASIC, 1=num[], 2=chr$[], 3=CODE)
;   #214E-#214F (filelen)     : Długość tego bloku (lub adres starej tablicy w DATA)
;   #2150-#2151 (start)       : Adres początkowy bloku CODE / linia autostartu
;   #2152-#2153               : Przy LOAD - długość programu w języku BASIC
;   #2154-#23FF               : Pamięć wolna (684 bajty; #2155 używane przez INPUT*)
; ============================================================================
;
;       zasm -uw 2068.asm
;
#target rom
#code TC2068,0,4096;
;
	ORG	$00
;
; ----------------------------------------------------------------------------
; Wektor resetu (#0000): blokuje przerwania i skacze do procedury startowej
; oraz inicjalizacji pamięci w J057d (#057D).
; ----------------------------------------------------------------------------
	di			; Zablokuj przerwania po resecie
	jp	J057d		; Skocz do procedury startowej (J057d)
;
	ORG	$08
; ----------------------------------------------------------------------------
; Wektor #0008 (RST 8 / ti_on): skok do rozdzielacza J0039.
; Miejsce między #0008 a #0010 wymusza krótki skok wzgl. zamiast pełnego kodu.
; ----------------------------------------------------------------------------
J0008:	jr	J0039		; Skocz do obsługi wejścia shadow ROM (#0039)
;
	ORG	$10
; ----------------------------------------------------------------------------
; Wektor #0010 (RST 10h): trampolina cbas_i (J0305) do wywoływania procedur
; głównego ROM Timex 2068 z wnętrza shadow ROM.
; ----------------------------------------------------------------------------
	jp	J0305		; cbas_i (J0305)
;
; ----------------------------------------------------------------------------
; J0013 (read_key) - Odczyt pojedynczego klawisza z klawiatury Timex 2068.
; Wykorzystuje procedurę KEYBOARD (#02B0) z głównego ROM TC2068 przez RST 10h.
; Wyjście:
;   A = 0 (flaga Z)  - brak nowego klawisza
;   A != 0 (flaga NZ)- kod ASCII klawisza zamieniony na wielką literę
; ----------------------------------------------------------------------------
J0013:	res	5,(iy+$01)	; Skasuj bit 5 FLAGS (brak nowego klawisza)
	set	3,(iy+$01)	; Ustaw bit 3 FLAGS (tryb K)
	rst	10h		; Wywołaj procedurę głównego ROM TC2068
	defw	$02b0		; KEYBOARD ($02B0 w ROM TC2068)
	xor	a		; Domyślnie A = 0 (brak klawisza)
	bit	5,(iy+$01)	; Sprawdź bit 5 FLAGS (czy jest nowy klawisz)
	ret	z		; Jeśli nie, zwróć A = 0, Z = 1
	ld	a,($5c08)	; LAST_K ($5C08) - kod wciśniętego klawisza
	cp	$61		; Poniżej 'a' ($61)?
	ret	c		; Tak -> zostaw bez zmian
	and	$DF		; Zamień małą literę ('a'..'z') na wielką ('A'..'Z')
	ret			;
;
; ----------------------------------------------------------------------------
; J002d - Wydruk znaku nowej linii (CR, kod $0D) na bieżący strumień.
; ----------------------------------------------------------------------------
J002d:	ld	a,$0D		; Kod ENTER / nowej linii
	rst	10h		; cbas_i
	defw	$0010		; PRINT_CHAR ($0010)
	ret			;
;
	ORG	$38
; ----------------------------------------------------------------------------
; Wektor przerwania maskowalnego IM 1 (#0038): pusty powrót przy włączonym
; shadow ROM.
; ----------------------------------------------------------------------------
	ret			;
;
; ----------------------------------------------------------------------------
; J0039 - Rozdzielacz wejść RST 8 oraz analizator nagłówka rozkazów TOS.
; Rozróżnia przypadki wywołania:
;   1) IY == 0 (J003e) : Celowe włączenie shadow ROM z RAM -> zdejmuje ramkę i wraca.
;   2) Flagi powrotu w $213A (system_flags):
;      - bit 2: trwało SCANNING ($2854) -> J022a
;      - bit 4: trwało LOOK_VARS ($2C70) -> J064c
;      - bit 5: trwało FIND_INT1/2 ($1F1E/$1F23) -> J024e
;      - bit 0: normalny powrót z cbas_i -> kasuje bit 0, odtwarza HL i wraca
;   3) Przechwycony błąd BASIC: cofa CH_ADD ($5C5D) wstecz szukając tokenu
;      słowa kluczowego (>= $A5; zatrzymuje się na znaczniku końca linii $80).
;      Po znalezieniu tokenu w tablicy D0264 pomija ewentualne spacje i sprawdza,
;      czy po słowie kluczowym występuje '*' ($2A). Jeśli tak, uruchamia parser
;      deskryptora (J00ad); w przeciwnym razie przekazuje sterowanie do ($213B).
; ----------------------------------------------------------------------------
J0039:	push	hl		; Zachowaj HL i AF na stosie
	push	af		;
	push	iy		; Sprawdź czy IY == 0 (przez HL)
	pop	hl		;
J003e:	ld	a,h		;
	or	l		;
	jr	nz,J0045	; IY != 0 -> wejście z BASIC-u lub powrót z CBAS
	pop	af		; IY == 0 -> tylko przełączono pamięć na shadow ROM
	pop	hl		; Odtwórz rejestry
	ret			; Wróć z włączonym shadow ROM
;
J0045:	pop	af		; Zdejmij AF (HL nadal na stosie)
	ld	hl,$213a	; system_flags ($213A)
	bit	2,(hl)		; Czy wywołano podczas SCANNING ($2854)?
	jp	nz,J022a	; Tak -> obsługa powrotu / błędu ze SCANNING
	bit	4,(hl)		; Czy wywołano podczas LOOK_VARS ($2C70)?
	jp	nz,J064c	; Tak -> obsługa powrotu / błędu z LOOK_VARS
	bit	5,(hl)		; Czy wywołano podczas FIND_INT1/2?
	jp	nz,J024e	; Tak -> obsługa błędu przepełnienia liczby całkowitej
	bit	0,(hl)		; Czy to powrót z wywołania procedury ROM via RST 10h?
	res	0,(hl)		; Zawsze wyzeruj bit 0
	pop	hl		; Odtwórz HL
	ret	nz		; Jeśli bit 0 był ustawiony -> wróć za defw w cbas_i
	; --- Analiza potencjalnego rozkazu TOS (cofnięcie do tokenu >= $A5) ---
	ld	hl,($5C5D)	; CH_ADD ($5C5D) - aktualna pozycja w linii BASIC
	ld	($213F),hl	; ch_add_tmp ($213F) - zachowaj CH_ADD na wypadek błędu
J0064:	dec	hl		; Cofaj wskaźnik w poszukiwaniu tokenu słowa kluczowego
	ld	a,(hl)		;
	cp	$A5		; Czy to token BASIC (>= $A5, od RND wzwyż)?
	jr	nc,J0070	; Tak -> sprawdź w tablicy rozkazów TOS
	cp	$80		; Czy osiągnięto znacznik końca/początku ($80)?
	jr	z,J008b		; Tak -> brak tokenu, przekaż do obsługi błędu ($213B)
	jr	J0064		; Szukaj dalej wstecz
;
J0070:	ld	($5C5D),hl	; CH_ADD ($5C5D) - ustaw wskaźnik na znaleziony token
	ld	de,D0264	; DE = początek tablicy definicji rozkazów TOS
	ld	a,(hl)		;
	ld	b,a		; B = szukany token rozkazu
	ex	de,hl		; HL = wskaźnik w tablicy D0264, DE = CH_ADD
	ld	a,(hl)		; Pobierz pierwszy token z tablicy
J007a:	cp	b		; Czy pasuje do szukanego tokenu?
	jr	z,J0099		; Tak -> sprawdź czy po tokenie stoi '*'
J007d:	cp	$FE		; Przeskakuj deskryptor składni aż do znacznika $FE
	inc	hl		;
	ld	a,(hl)		;
	jr	nz,J007d	;
	inc	hl		; Pomiń 3 bajty za $FE (rozmiar ramki stosu + adres wykonania)
	inc	hl		;
	inc	hl		;
	ld	a,(hl)		; Pobierz token kolejnego wpisu
	cp	$FF		; Czy osiągnięto koniec tablicy ($FF)?
	jr	nz,J007a	; Nie -> sprawdzaj kolejny wpis
J008b:	ld	hl,($213B)	; error_proc ($213B) - domyślnie J008f (lub własne rozszerzenie)
	jp	(hl)		; Przekaż obsługę błędu dalej
;
; ----------------------------------------------------------------------------
; J008f - Domyślna procedura obsługi błędu nieznanego rozkazu (wskazywana przez
; $213B). Odtwarza CH_ADD z ch_add_tmp ($213F), wrzuca na stos adres $000B
; w głównym ROM TC2068 i wyłącza shadow ROM (J0603).
; ----------------------------------------------------------------------------
J008f:	ld	hl,$000b	; Adres kontynuacji obsługi błędu w ROM TC2068
	push	hl		;
	ld	hl,($213F)	; ch_add_tmp ($213F) - przywróć pierwotną pozycję CH_ADD
	jp	J0603		; ti_ret (J0603) - EI; RET (wyłącz shadow ROM)
;
; ----------------------------------------------------------------------------
; J0099 / J00ad - Weryfikuje obecność '*' po tokenie (z pominięciem spacji),
; po czym interpretuje deskryptor składni z tablicy D0264 za pomocą tablicy
; skoków D00da aż do znacznika $FE. Następnie wywołuje J0326 (oczyszczenie stosu
; i sprawdzenie końca linii / trybu SYNTAX) i w trybie RUN skacze pod adres
; wykonawczy z powrotem do J06ce (return_proc $213D).
; ----------------------------------------------------------------------------
J0099:	inc	de		; Przesuń CH_ADD za token (pomijając ewentualne spacje)
	ld	($5C5D),de	; CH_ADD ($5C5D)
	ld	a,(de)		;
	cp	$20		; Spacja ($20)?
	jr	z,J0099		; Tak -> pomiń spację
	cp	$2A		; Gwiazdka '*' ($2A)?
	jr	nz,J008b	; Nie -> to nie rozkaz TOS, oddaj do obsługi błędu ($213B)
	inc	hl		; Przesuń HL na pierwszy bajt deskryptora składni
	push	hl		;
	rst	10h		; cbas_i
	defw	$0020		; GET_CHAR ($0020) - pomiń '*' i pobierz pierwszy znak argumentu
	pop	hl		; HL = wskaźnik w deskryptorze rozkazu
J00ad:	ld	de,D00da	; DE = baza tablicy adresów procedur parsujących
	ld	a,(hl)		; Pobierz kod elementu składni (parzysty indeks)
	cp	$FE		; Czy koniec części składniowej ($FE)?
	jr	z,J00cd		; Tak -> przejdź do finalizacji i wykonania
	add	a,e		; Wylicz adres wpisu w D00da: DE + A
	ld	e,a		;
	jr	nc,J00ba	;
	inc	d		;
J00ba:	push	hl		; Zachowaj bieżącą pozycję w deskryptorze
	ld	hl,J00c9	; Adres powrotu po wykonaniu procedury parsującej
	push	hl		;
	ex	de,hl		; Pobierz adres docelowy procedury z D00da
	ld	e,(hl)		;
	inc	hl		;
	ld	d,(hl)		;
	push	de		; Wrzuć adres procedury na stos (wywołanie przez RET)
	ld	hl,($5C5D)	; HL = CH_ADD (przekazywane do procedury parsującej)
	ret			; Skocz do procedury parsującej
;
J00c9:	pop	hl		; Odtwórz wskaźnik w deskryptorze
	inc	hl		; Przejdź do kolejnego bajtu deskryptora
	jr	J00ad		; Powtórz pętlę
;
J00cd:	call	J0326		; Zdejmij ramkę stosu ROM, sprawdź ':'/CR oraz tryb SYNTAX/RUN
	inc	hl		; W trybie RUN: pobierz 16-bitowy adres procedury wykonawczej
	ld	e,(hl)		;
	inc	hl		;
	ld	d,(hl)		;
	ex	de,hl		; HL = adres procedury wykonawczej rozkazu
	ld	de,J06ce	; Adres powrotu: J06ce (skok do return_proc $213D)
	push	de		;
	jp	(hl)		; Uruchom procedurę wykonawczą rozkazu TOS
;
; ----------------------------------------------------------------------------
; D00da - Tablica skoków procedur parsujących używanych w deskryptorach D0264.
; Indeksowana parzystymi wartościami: $00, $02, ..., $1E.
; ----------------------------------------------------------------------------
D00da:	defw	J00fd		; $00: Wyrażenie liczbowe 8-bit -> tmp_1 ($2134)
	defw	J010e		; $02: Wyrażenie tekstowe (string) -> stos kalkulatora
	defw	J0129		; $04: Pojedynczy znak z listy dozwolonej w deskryptorze -> tmp_2
	defw	J0158		; $06: Opcjonalnie '; liczba16' (długość rekordu) -> rec_num, bit 3
	defw	J0182		; $08: Wymagane '; string [;AT liczba16]' -> rec_num
	defw	J01b9		; $0A: Opcjonalna liczba 8-bit -> tmp_1 (domyślnie $80)
	defw	J01c5		; $0C: Opcjonalny string lub opcja 'N' -> tmp_1
	defw	J01d0		; $0E: Opcjonalna flaga 'N' przed końcem linii -> tmp_1 (0 lub 1)
	defw	J0202		; $10: Opcjonalnie 'TO string' -> tmp_1 = $CC lub 0
	defw	J0219		; $12: Wymagany separator ';' ($3B)
	defw	J01f0		; $14: Opcjonalna flaga 'D' przed końcem linii -> tmp_1 (0 lub 1)
	defw	J01f7		; $16: Przenieś tmp_1 -> tmp_4 i sprawdź opcjonalne 'D'
	defw	J0952		; $18: Parser składni dla rozkazu SAVE *
	defw	J0b7f		; $1A: Parser składni dla rozkazu LOAD *
	defw	J0867		; $1C: Parser i wykonanie rozkazu LIST *
	defw	J079e		; $1E: Parser i wykonanie rozkazu INPUT *
;
; ----------------------------------------------------------------------------
; J00fa - Skok pomocniczy zgłaszający błąd składni ("C Nonsense in BASIC").
; ----------------------------------------------------------------------------
J00fa:	jp	J043e		; Błąd $0B
;
; ----------------------------------------------------------------------------
; J00fd (kod $00) - Parsuje obowiązkowe wyrażenie liczbowe i zapisuje wynik
; jako bajt 8-bitowy w tmp_1 ($2134).
; ----------------------------------------------------------------------------
J00fd:	call	J0222		; Wywołaj SCANNING ($2854); Z=1 oznacza string, Z=0 liczbę
	jr	z,J00fa		; Jeśli string zamiast liczby -> błąd składni
	bit	7,(iy+$01)	; Sprawdź tryb (bit 7 FLAGS: 0=SYNTAX, 1=RUN)
	ret	z		; W trybie sprawdzania składni zakończ tutaj
	call	J023e		; W trybie RUN: pobierz liczbę 8-bit ze stosu (FIND_INT1)
	ld	($2134),a	; tmp_1 ($2134) - zapisz wynik
	ret			;
;
; ----------------------------------------------------------------------------
; J010e (kod $02) - Parsuje obowiązkowe wyrażenie tekstowe (string).
; Po powrocie ze SCANNING cofa CH_ADD do znaku '$' lub '"' i wywołuje
; GET_CHAR (#0020), aby CH_ADD wskazywało na kolejny token po stringu.
; ----------------------------------------------------------------------------
J010e:	call	J0222		; Wywołaj SCANNING ($2854)
	jr	nz,J00fa	; Jeśli wynik nie jest stringiem -> błąd składni
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
J0116:	ld	a,(hl)		; Cofaj wskaźnik do '$' (zmienna) lub '"' (literał)
	cp	$24		; '$'
	jr	z,J0122		;
	cp	$22		; '"'
	jr	z,J0122		;
	dec	hl		;
	jr	J0116		;
;
J0122:	ld	($5C5D),hl	; CH_ADD ($5C5D)
	rst	10h		; cbas_i
	defw	$0020		; GET_CHAR ($0020) - przejdź na znak po '$' / '"'
	ret			;
;
; ----------------------------------------------------------------------------
; J0129 (kod $04) - Sprawdza czy bieżący znak spod CH_ADD należy do listy
; dozwolonych znaków umieszczonej bezpośrednio po bajcie $04 w deskryptorze
; D0264 i zakończonej bajtem $00.
; Małe litery zamienia na wielkie (odejmując $20 dla kodów >= $5B; dla tokenu
; 'TO' ($CC) daje to $CC - $20 = $AC, co jest wykorzystywane w LET / MOVE).
; Wyjście: dopasowany znak trafia do tmp_2 ($2136), a wskaźnik deskryptora na
; stosie zostaje przesunięty za bajt $00 kończący listę.
; ----------------------------------------------------------------------------
J0129:	call	J025e		; Czy to koniec instrukcji (CR lub ':')?
	jr	z,J00fa		; Tak -> brak wymaganego znaku, błąd składni
	cp	$5B		; Znak poniżej '['?
	jr	c,J0134		; Tak -> nie konwertuj
	sub	$20		; Zamień małą literę na wielką (lub $CC -> $AC)
J0134:	ld	hl,$0000	; Odczytaj ze stosu zapisaną pozycję w deskryptorze
	add	hl,sp		;
	inc	hl		;
	inc	hl		;
	ld	e,(hl)		; DE = adres bajtu $04 w deskryptorze
	inc	hl		;
	ld	d,(hl)		;
	inc	de		; DE = początek listy dozwolonych znaków
	ld	b,a		; B = badany znak
J013f:	ld	a,(de)		; Pobierz kolejny dozwolony znak z tablicy
	and	a		; Czy to terminator listy $00?
	jr	z,J00fa		; Tak -> znak niepasujący, błąd składni
	cp	b		; Czy pasuje?
	jr	z,J0149		; Tak -> zaakceptuj
	inc	de		;
	jr	J013f		;
;
J0149:	ld	($2136),a	; tmp_2 ($2136) - zapisz dopasowany znak/opcję
J014c:	inc	de		; Przesuń DE na koniec listy (do bajtu $00)
	ld	a,(de)		;
	and	a		;
	jr	nz,J014c	;
	ld	(hl),d		; Zaktualizuj wskaźnik deskryptora na stosie
	dec	hl		; (pętla J00ad zrobi jeszcze inc hl za bajt $00)
	ld	(hl),e		;
	rst	10h		; cbas_i
	defw	$0020		; GET_CHAR ($0020) - pobierz kolejny znak
	ret			;
;
; ----------------------------------------------------------------------------
; J0158 (kod $06) - Parsuje opcjonalny parametr długości rekordu po ';' (OPEN).
; Jeśli nie osiągnięto końca instrukcji: wymaga ';', pobiera 16-bitową liczbę
; do rec_num ($214B) i ustawia bit 3 w system_flags ($213A).
; Jeśli koniec instrukcji: zeruje bit 3 w system_flags ($213A).
; ----------------------------------------------------------------------------
J0158:	call	J025e		; Koniec instrukcji (CR / ':')?
	jr	z,J017b		; Tak -> brak długości rekordu
	call	J0219		; Wymagaj ';'
	call	J0222		; Parsuj wyrażenie przez SCANNING
	jp	z,J043e		; Jeśli string zamiast liczby -> błąd składni
	bit	7,(iy+$01)	; Tryb SYNTAX czy RUN?
	ret	z		; W trybie SYNTAX wróć
	call	J0246		; W trybie RUN: pobierz 16-bitową liczbę (FIND_INT2)
	ld	($214B),bc	; rec_num ($214B) - zapisz długość rekordu
	ld	a,($213a)	; system_flags ($213A)
	set	3,a		; Bit 3 = podano długość rekordu
J0177:	ld	($213a),a	; system_flags ($213A)
	ret			;
;
J017b:	ld	a,($213a)	; system_flags ($213A)
	res	3,a		; Brak długości rekordu
	jr	J0177		;
;
; ----------------------------------------------------------------------------
; J0182 (kod $08) - Parsuje obowiązkowe '; wyrażenie_tekstowe' oraz opcjonalne
; '; AT numer_rekordu' (wykorzystywane przez PRINT * #n; expr$ [;AT rec]).
; J018b jest też wywoływane bezpośrednio przez INPUT * do parsowania ';AT rec'.
; Wynik numeru rekordu trafia do rec_num ($214B) (0 gdy pominięto AT).
; ----------------------------------------------------------------------------
J0182:	call	J0219		; Wymagaj ';'
	call	J0222		; Wywołaj SCANNING dla wyrażenia tekstowego
	jp	nz,J043e	; Jeśli wynik liczbowy zamiast tekstu -> błąd składni
J018b:	ld	hl,($5C5D)	; CH_ADD ($5C5D) - punkt wejścia używany także przez INPUT *
	ld	a,(hl)		;
	call	J025e		; Koniec instrukcji?
	jr	z,J01b2		; Tak -> brak klauzuli AT, wyzeruj rec_num
	call	J0219		; Wymagaj ';' przed AT
	cp	$AC		; Czy kolejny znak to token AT ($AC)?
	jp	nz,J043e	; Nie -> błąd składni
	rst	10h		; cbas_i
	defw	$0020		; GET_CHAR ($0020) - pobierz znak po AT
	call	J0222		; Parsuj wyrażenie liczbowe (numer rekordu)
	jp	z,J043e		; Jeśli string -> błąd składni
	bit	7,(iy+$01)	; Tryb SYNTAX czy RUN?
	ret	z		;
	call	J0246		; Pobierz numer rekordu jako liczbę 16-bit (FIND_INT2)
	ld	($214B),bc	; rec_num ($214B)
	ret			;
;
J01b2:	ld	hl,$0000	; Brak klauzuli AT -> rec_num = 0
	ld	($214B),hl	; rec_num ($214B)
	ret			;
;
; ----------------------------------------------------------------------------
; J01b9 (kod $0A) - Parsuje opcjonalny parametr liczbowy 8-bit (np. numer
; kanału w CLOSE *). Gdy brak parametru, zapisuje $80 do tmp_1 ($2134).
; ----------------------------------------------------------------------------
J01b9:	call	J025e		; Koniec instrukcji?
	jp	nz,J00fd	; Nie -> parsuj liczbę 8-bit do tmp_1
	ld	a,$80		; Brak parametru -> wartość domyślna $80
	ld	($2134),a	; tmp_1 ($2134)
	ret			;
;
; ----------------------------------------------------------------------------
; J01c5 (kod $0C) - Parsuje opcjonalny string oraz opcjonalny modyfikator 'N'.
; Jeśli podano string, ustawia tmp_1 = $80 i wywołuje J010e.
; Jeśli nie podano stringu, przechodzi do J01d0 (sprawdzenie 'N' lub końca).
; ----------------------------------------------------------------------------
J01c5:	call	J025e		; Koniec instrukcji?
	ld	a,$80		; Domyślnie tmp_1 = $80 (obecność argumentu dla CAT/GOSUB)
	ld	($2134),a	; tmp_1 ($2134)
	jp	nz,J010e	; Jeśli są znaki -> parsuj wyrażenie stringowe
;
; ----------------------------------------------------------------------------
; J01d0 (kod $0E) - Sprawdza opcjonalną flagę 'N' (np. SAVE * ... N = nadpisz
; bez pytania "Supersede?") przed końcem instrukcji (CR lub ':' po AND $DF).
; Wyjście: tmp_1 ($2134) = 1 jeśli podano 'N', lub 0 jeśli koniec linii.
; ----------------------------------------------------------------------------
J01d0:	ld	a,(hl)		; Pobierz znak spod CH_ADD
	and	$DF		; Zamień na wielką literę
	cp	$4E		; Czy to 'N'?
J01d5:	jr	z,J01e7		; Tak -> ustaw tmp_1 = 1 i przejdź do kolejnego znaku
	cp	$0D		; Czy to koniec linii CR ($0D)?
	jr	z,J01e2		; Tak -> ustaw tmp_1 = 0
	cp	$1A		; Czy to ':' ($3A & $DF == $1A)?
	jr	z,J01e2		; Tak -> ustaw tmp_1 = 0
	jp	J043e		; Inny znak -> błąd składni
;
J01e2:	xor	a		; Brak flagi -> tmp_1 = 0
	ld	($2134),a	; tmp_1 ($2134)
	ret			;
;
J01e7:	ld	a,$01		; Podano flagę ('N' lub 'D') -> tmp_1 = 1
	ld	($2134),a	; tmp_1 ($2134)
	rst	10h		; cbas_i
	defw	$0020		; GET_CHAR ($0020) - pobierz kolejny znak
	ret			;
;
; ----------------------------------------------------------------------------
; J01f0 (kod $14) - Sprawdza opcjonalną flagę 'D' przed końcem instrukcji.
; Wykorzystuje wspólną logikę w J01d5 (tmp_1 = 1 dla 'D', 0 dla CR / ':').
; ----------------------------------------------------------------------------
J01f0:	ld	a,(hl)		;
	and	$DF		; Na wielką literę
	cp	$44		; Czy to 'D'?
	jr	J01d5		; Wspólne rozgałęzienie z J01d0
;
; ----------------------------------------------------------------------------
; J01f7 (kod $16) - Przenosi tmp_1 ($2134) do tmp_4 ($2139), a jeśli tmp_1 != 0
; dodatkowo parsuje opcjonalną flagę 'D' do tmp_1 (FORMAT / GOSUB).
; ----------------------------------------------------------------------------
J01f7:	ld	a,($2134)	; tmp_1 ($2134)
	ld	($2139),a	; tmp_4 ($2139) - zapamiętaj flagę wcześniejszego parametru
	and	a		; Czy tmp_1 == 0?
	jr	nz,J01f0	; Jeśli != 0, sprawdź jeszcze opcjonalne 'D'
	jr	J01e2		; Jeśli 0, wyzeruj tmp_1 i wróć
;
; ----------------------------------------------------------------------------
; J0202 (kod $10) - Parsuje opcjonalną klauzulę 'TO string' (używane w FORMAT).
; Jeśli koniec instrukcji -> tmp_1 = 0.
; Jeśli nie koniec -> wymaga tokenu TO ($CC), wpisuje $CC do tmp_1 i parsuje string.
; ----------------------------------------------------------------------------
J0202:	xor	a		; Domyślnie tmp_1 = 0
	ld	($2134),a	; tmp_1 ($2134)
	ld	a,(hl)		;
	call	J025e		; Koniec instrukcji?
	ret	z		; Tak -> brak TO
	cp	$CC		; Czy to token TO ($CC)?
	jp	nz,J043e	; Nie -> błąd składni
	ld	($2134),a	; tmp_1 ($2134) = $CC (sygnalizuje obecność drugiego stringu)
	rst	10h		; cbas_i
	defw	$0020		; GET_CHAR ($0020)
	jp	J010e		; Parsuj drugi string
;
; ----------------------------------------------------------------------------
; J0219 (kod $12) - Wymaga znaku średnika ';' ($3B) w rejestrze A; jeśli jest
; inny znak, zgłasza błąd składni (J043e). Po dopasowaniu pobiera kolejny znak.
; ----------------------------------------------------------------------------
J0219:	cp	$3B		; Czy to ';'?
	jp	nz,J043e	; Nie -> błąd składni
	rst	10h		; cbas_i
	defw	$0020		; GET_CHAR ($0020)
	ret			;
;
; ----------------------------------------------------------------------------
; J0222 / J022a - Bezpieczne wywołanie ewaluatora wyrażeń SCANNING ($2854)
; z głównego ROM Timex 2068.
; Ustawia bit 2 w system_flags ($213A), dzięki czemu zarówno normalny powrót
; ze SCANNING, jak i przerwanie błędem RST 8 w jego wnętrzu, trafiają do J022a.
; Wyjście z J022a:
;   - w razie błędu RST 8 wewnątrz SCANNING: skok do J0438 (przepisanie błędu ROM)
;   - po poprawnym wykonaniu: sprawdza bit 6 (iy+$01) -> Z=1 dla stringu, Z=0 dla liczby.
; ----------------------------------------------------------------------------
J0222:	ld	hl,$213a	; system_flags ($213A)
	set	2,(hl)		; Oznacz trwanie procedury SCANNING
	rst	10h		; cbas_i
	defw	$2854		; SCANNING ($2854 w ROM TC2068) - analiza wyrażenia BASIC
J022a:	res	2,(hl)		; Wyzeruj flagę SCANNING (bit 2) i powrotu CBAS (bit 0)
	res	0,(hl)		;
	pop	hl		; Zdejmij zapamiętane HL ze stosu (z J0039)
	pop	de		; Zdejmij adres powrotu / adres błędu ze stosu
	ld	hl,J022a	; Jeśli DE == J022a, SCANNING wróciło normalnie
	and	a		;
	sbc	hl,de		;
	jp	nz,J0438	; DE != J022a -> w SCANNING wystąpił RST 8 (DE = adres błędu)
	bit	6,(iy+$01)	; FLAGS bit 6: 0 = wartość tekstowa, 1 = wartość liczbowa
	ret			;
;
; ----------------------------------------------------------------------------
; J023e / J0246 / J024e - Bezpieczne pobranie liczby całkowitej ze stosu
; kalkulatora Timex 2068:
;   J023e -> FIND_INT1 ($1F1E) -> 8-bitowy wynik w A
;   J0246 -> FIND_INT2 ($1F23) -> 16-bitowy wynik w BC
; Ustawia bit 5 w system_flags ($213A). Jeśli procedura ROM zgłosi błąd
; przepełnienia ("Integer out of range", RST 8 -> adres powrotu $1EA0),
; J024e przechwytuje go i przekazuje kod błędu do J0438.
; ----------------------------------------------------------------------------
J023e:	ld	hl,$213a	; system_flags ($213A)
	set	5,(hl)		; Oznacz trwanie FIND_INT1/2
	rst	10h		; cbas_i
	defw	$1F1E		; FIND_INT1 ($1F1E w ROM TC2068) - pobierz bajt ze stosu
J0246:	ld	hl,$213a	; system_flags ($213A)
	set	5,(hl)		; Oznacz trwanie FIND_INT1/2
	rst	10h		; cbas_i
	defw	$1F23		; FIND_INT2 ($1F23 w ROM TC2068) - pobierz słowo 16-bit
J024e:	res	5,(hl)		; Skasuj bit 5 i bit 0 system_flags
	res	0,(hl)		;
	pop	hl		; Zdejmij HL z J0039
	pop	de		; Pobierz adres powrotu / błędu ze stosu
	ld	hl,$1EA0	; Adres tuż za instrukcją RST 8 w FIND_INT w ROM TC2068
	and	a		;
	sbc	hl,de		; Czy błąd pochodzi z przepełnienia w FIND_INT1/2?
	ret	nz		; Nie -> normalny powrót
	jp	J0438		; Tak -> odczytaj kod błędu spod ($1EA0) i zgłoś błąd
;
; ----------------------------------------------------------------------------
; J025e - Sprawdza czy znak w A oznacza koniec instrukcji BASIC:
;         CR ($0D) lub dwukropek ':' ($3A).
; Wyjście: flaga Z = 1 jeśli koniec instrukcji, Z = 0 w przeciwnym razie.
; ----------------------------------------------------------------------------
J025e:	cp	$0D		; ENTER / koniec linii ($0D)
	ret	z		;
	cp	$3A		; Separator instrukcji ':' ($3A)
	ret			;
;
; ----------------------------------------------------------------------------
; D0264 - Tablica definicji wszystkich rozkazów TOS rozpoznawanych po '*'.
; Format pojedynczego wpisu:
;   1 bajt : Token słowa kluczowego BASIC (np. $CF = CAT)
;   N bajtów: Sekwencja parzystych indeksów procedur parsujących z tablicy D00da
;             (indeks $04 ma bezpośrednio po sobie listę dozwolonych znaków
;              zakończoną bajtem $00)
;   1 bajt : $FE - znacznik końca deskryptora składni
;   1 bajt : Liczba bajtów ramek stosu ROM do usunięcia (przekazywana do J0326)
;   2 bajty: Adres procedury wykonawczej w shadow ROM (little-endian)
; Cała tablica kończy się bajtem $FF.
; UWAGA: W odróżnieniu od wersji 2048, wpis dla NEXT ma tu poprawny token $F3
; (zamiast błędnego $FF), dzięki czemu rozkaz NEXT * jest osiągalny.
; ----------------------------------------------------------------------------
D0264:	defb    $CF,$0C,$FE,$0A,$15,$07                                                 ; CAT * ["maska"]
        defb    $EF,$1A,$FE,$06,$08,$0C                                                 ; LOAD * "nazwa" [...]
        defb    $F8,$18,$FE,$06,$C9,$09                                                 ; SAVE * "nazwa" [...] [N]
        defb    $D3,$00,$12,$02,$12,$04,$49,$4F,$41,$52,$00,$06,$FE,$0A,$CE,$08         ; OPEN * nr;"nazwa";I|O|A|R[;rek]
        defb    $D4,$0A,$FE,$0A,$BE,$08                                                 ; CLOSE * [nr]
        defb    $F5,$04,$23,$00,$00,$08,$FE,$0C,$44,$07                                 ; PRINT * #nr;expr$ [;AT rec]
        defb    $EE,$04,$23,$00,$00,$12,$1E,$FE,$00,$00,$00                             ; INPUT * #nr;var$ [;AT rec]
        defb    $F0,$1C,$FE,$00,$71,$08                                                 ; LIST * [#nr]
        defb    $E5,$04,$23,$00,$00,$FE,$0C,$48,$08                                     ; RESTORE * #nr
        defb    $D5,$02,$FE,$06,$76,$0C                                                 ; MERGE * "nazwa"
        defb    $EC,$02,$14,$FE,$0A,$39,$08                                             ; GOTO * "komenda" [D]
        defb    $ED,$0C,$16,$FE,$0A,$29,$08                                             ; GOSUB * ["komenda"] [D]
        defb    $FC,$FE,$0C,$43,$08                                                     ; DRAW *
        defb    $D0,$02,$10,$16,$FE,$0A,$6D,$0E                                         ; FORMAT * "nazwa" [TO "cel"] [D]
        defb    $D2,$02,$0E,$FE,$0A,$A4,$08                                             ; ERASE * "nazwa" [N]
        defb    $F1,$02,$04,$AC,$00,$02,$FE,$08,$4E,$09                                 ; LET * "nowa" TO "stara" ($CC-$20=$AC)
        defb    $D1,$02,$04,$AC,$00,$02,$FE,$0A,$16,$09                                 ; MOVE * "zrodlo" TO "cel" ($CC-$20=$AC)
        defb    $E9,$02,$FE,$06,$AF,$08                                                 ; DIM * "nazwa"
        defb    $AB,$02,$04,$50,$55,$56,$49,$00,$FE,$04,$89,$0E                         ; ATTR * "nazwa" P|U|V|I
        defb    $F3,$0C,$FE,$08,$53,$08                                                 ; NEXT * ["arg"]
        defb    $FF                                                                     ; * EOT *
;
; ----------------------------------------------------------------------------
; J0305 (cbas_i) - Trampolina wywołująca procedurę z głównego ROM Timex 2068
; z wnętrza shadow ROM (wywoływana przez RST 10h lub #061D).
; Sposób wywołania:
;   rst 10h
;   defw adres_w_ROM_TC2068
; Działanie:
;   1. Zachowuje HL w ch_add_tmp ($213F) oraz DE w cbas_de_tmp ($2141).
;   2. Pobiera adres docelowy ze słowa umieszczonego bezpośrednio po RST 10h
;      i poprawia adres powrotu na stosie, aby wskazywał za 'defw'.
;   3. Ustawia bit 0 system_flags ($213A), wrzuca na stos adres J0008
;      (powrót przez RST 8) oraz adres docelowy w głównym ROM TC2068.
;   4. Odtwarza HL i DE i skacze do J0603 (EI; RET), wyłączając shadow ROM.
; ----------------------------------------------------------------------------
J0305:	ld	($213F),hl	; cbas_i (J0305) - zachowaj HL w ch_add_tmp ($213F)
	ld	($2141),de	; Zachowaj DE w cbas_de_tmp ($2141)
	pop	hl		; Pobierz adres wskazujący na słowo 'defw'
	ld	e,(hl)		; Odczytaj docelowy adres procedury ROM TC2068 do DE
	inc	hl		;
	ld	d,(hl)		;
	inc	hl		; Przesuń HL za 'defw' (właściwy adres powrotu)
	push	hl		; Odłóż poprawiony adres powrotu na stos
	ld	hl,$213a	; system_flags ($213A)
	set	0,(hl)		; Bit 0 = oczekiwany powrót przez #0008 z ROM TC2068
	ld	hl,J0008	; ti_on (J0008) - po RET z ROM TC2068 przełączy na shadow ROM
	push	hl		;
	push	de		; Adres procedury w ROM TC2068 (zdjęty przez RET w J0603)
	ld	hl,($213F)	; Odtwórz oryginalne HL i DE dla wywoływanej procedury
	ld	de,($2141)	; cbas_de_tmp ($2141)
	jp	J0603		; ti_ret (J0603) - EI; RET -> wyłącz shadow ROM i skocz do (DE)
;
; ----------------------------------------------------------------------------
; J0326 / J032f - Oczyszczenie stosu z ramek głównego ROM oraz weryfikacja
; końca instrukcji i trybu wykonania (SYNTAX vs RUN).
; Wejście:
;   HL = wskaźnik na bajt $FE w deskryptorze D0264 (J0326)
;        lub B = liczba bajtów do usunięcia ze stosu (J032f)
; Działanie:
;   - Zdejmuje z głębi stosu B bajtów (powstałych w ROM TC2068 przed RST 8).
;   - Sprawdza, czy pod CH_ADD znajduje się ':' lub CR (koniec instrukcji).
;   - Jeśli trwa tryb sprawdzania składni (FLAGS bit 7 == 0), podmienia powrót
;     na STMT_NEXT ($1B4A w ROM TC2068) i wychodzi przez J0603.
;   - W trybie wykonania (RUN) wraca do J00cd.
; ----------------------------------------------------------------------------
J0326:	inc	hl		; Przejdź na bajt rozmiaru ramki stosu za $FE
	ld	($213F),hl	; ch_add_tmp ($213F) - zapamiętaj pozycję w deskryptorze
	ld	a,(hl)		; A = liczba bajtów do usunięcia ze stosu
	or	a		;
	jr	z,J0334		; Jeśli 0, nic nie zdejmuj
	ld	b,a		;
J032f:	pop	hl		; Zachowaj adres powrotu do wywołującego (J00cd)
J0330:	inc	sp		; Usuń B bajtów ramek ROM ze stosu
	djnz	J0330		;
	push	hl		; Odłóż adres powrotu z powrotem na stos
J0334:	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	a,(hl)		; Sprawdź znak na końcu polecenia
	call	J025e		; Czy to CR lub ':'?
	jp	nz,J043e	; Nie -> nadmiarowe znaki, błąd składni ($0B)
	ld	hl,($213F)	; Przywróć HL = wskaźnik w deskryptorze (dla J00cd)
	bit	7,(iy+$01)	; Sprawdź bit 7 FLAGS (0=SYNTAX, 1=RUN)
	ret	nz		; W trybie RUN wróć do J00cd, by wykonać komendę
	ld	hl,$1B4A	; STMT_NEXT ($1B4A w ROM TC2068) - w trybie SYNTAX kontynuuj
	ex	(sp),hl		; Podmień adres powrotu na STMT_NEXT
	jp	J0603		; ti_ret (J0603) - wyłącz shadow ROM i skocz do $1B4A
;
; ----------------------------------------------------------------------------
; J034d (putcom_i) - Wysyła blok rozkazu (komendy) o długości 13 bajtów
; ($2100-$210C) do stacji FDD3000 przez port #EF.
; Wejście:
;   ($2100) = kod komendy (ustawiony przez wywołującego)
;   AF, BC, DE, HL, IX, IY = parametry komendy (zapisywane do $2101-$210C)
; Wyjście:
;   Z = 1 jeśli wysłano poprawnie; przy naciśnięciu BREAK (z $2009) -> J0440
; ----------------------------------------------------------------------------
J034d:	ld	($2103),bc	; putcom_i (J034d) - zapisz BC do $2103
	ld	($2105),de	; Zapisz DE do $2105
	ld	($2107),hl	; Zapisz HL do $2107
	push	af		; Zapisz AF do $2101/$2102
	pop	hl		;
	ld	($2101),hl	;
	ld	($2109),ix	; Zapisz IX do $2109
	ld	($210B),iy	; Zapisz IY do $210B
J0365:	ld	a,$C0		; Typ bloku: $C0 = blok komendy/rejestrów
	ld	($212F),a	; typ ($212F)
	ld	a,$0D		; Długość bloku: 13 bajtów ($2100-$210C)
	ld	($2130),a	;
J036f:	ld	hl,$2100	; mod ($2100) - początek bufora komendy
	call	J0454		; putlock_i (J0454) - wyślij blok z kontrolą sumy i ACK
	ret	z		; Sukces (Z=1) -> powrót
	rst	10h		; Błąd transmisji -> sprawdź klawisz BREAK w ROM TC2068
	defw	$2009		; BREAK_KEY ($2009 w ROM TC2068)
	jr	c,J036f		; BREAK niewciśnięty -> ponawiaj próbę wysłania
	jp	J0440		; Wciśnięto BREAK -> zgłoś błąd w BASIC-u
;
; ----------------------------------------------------------------------------
; J037e (putdat_i) - Wysyła blok danych z bufora bufdat ($2000) do stacji FDD3000.
; Wejście:
;   A = liczba bajtów do wysłania (0 oznacza 256 bajtów)
; Wyjście:
;   Z = 1 po pomyślnym przesłaniu, w razie BREAK -> J0440
; ----------------------------------------------------------------------------
J037e:	ld	($2130),a	; putdat_i (J037e) - zapisz długość bloku ($2130)
	ld	a,$D0		; Typ bloku: $D0 = blok danych
	ld	($212F),a	;
J0386:	ld	hl,$2000	; bufdat ($2000) - początek bufora danych
	call	J0454		; putlock_i (J0454) - wyślij blok
	ret	z		; Sukces (Z=1) -> powrót
	rst	10h		; Sprawdź klawisz BREAK
	defw	$2009		; BREAK_KEY ($2009)
	jr	c,J0386		; BREAK niewciśnięty -> ponów transmisję
	jp	J0440		; Wciśnięto BREAK -> przerwij błędem
;
; ----------------------------------------------------------------------------
; J0395 (getheader_i) - Odbiera blok ze stacji FDD3000 (z ponowieniami do skutku
; lub do wciśnięcia BREAK) i sprawdza czy jest to blok komendy ($C0) czy danych ($D0).
; Wyjście:
;   Carry = 1 : odebrano blok komendy ($C0); rejestry AF, BC, DE, HL, IX
;               zostają odtworzone z $2101-$210A.
;   Carry = 0 : odebrano blok danych ($D0) w bufdat ($2000).
; ----------------------------------------------------------------------------
J0395:	call	J0495		; getheader_i (J0395) -> getblock_i (J0495)
	jr	z,J03a2		; Odebrano poprawnie (suma kontrolna OK)
	rst	10h		; Błąd transmisji -> sprawdź klawisz BREAK
	defw	$2009		; BREAK_KEY ($2009)
	jr	c,J0395		; Brak BREAK -> ponów odbiór
	jp	J043e		; BREAK -> przerwij błędem $0B
;
J03a2:	ld	a,($212F)	; typ ($212F)
	cp	$C0		; Czy odebrano blok komendy/odpowiedzi ($C0)?
	jr	z,J03ab		; Tak -> odtwórz rejestry i ustaw Carry = 1
	and	a		; Blok danych ($D0) -> wyzeruj Carry (C = 0)
	ret			;
;
J03ab:	ld	hl,($2101)	; Odtwórz rejestry przysłane przez FDD3000 z $2101-$210A
	push	hl		;
	pop	af		;
	ld	bc,($2103)	;
	ld	de,($2105)	;
	ld	hl,($2107)	;
	ld	ix,($2109)	;
	scf			; Carry = 1 oznacza blok komendy ($C0)
	ret			;
;
; ----------------------------------------------------------------------------
; J03c1 (print_message) - Wypisuje na ekranie ciąg znaków zakończony bajtem $00.
; Wejście:
;   HL = adres tekstu:
;        - dla $210D (H nieparzyste, bit 0 H == 1): drukuje maks. 32 znaki;
;        - dla $2000 (H parzyste, bit 0 H == 0): drukuje do 255 znaków do $00.
; Obsługuje pauzowanie wydruku klawiszami: 'S' (Stop) zatrzymuje wypisywanie
; do momentu wciśnięcia klawisza 'Q' (Quit pause).
; ----------------------------------------------------------------------------
J03c1:	push	hl		; print_message (J03c1) - zachowaj adres tekstu
	ld	a,$02		; Kanał 2 (górny ekran w TC2068)
	rst	10h		; cbas_i
	defw	$1230		; CHAN_OPEN ($1230 w ROM TC2068)
	ld	a,$FF		; Wyłącz zatrzymywanie ekranu komunikatem "scroll?"
	ld	($5C8C),a	; SCR_CT ($5C8C)
	call	J0013		; read_key (J0013) - sprawdź czy wciśnięto 'S'
	cp	$53		; 'S'?
	jr	nz,J03da	; Nie -> drukuj od razu
J03d3:	call	J0013		; Pauza: czekaj w pętli na klawisz 'Q'
	cp	$51		; 'Q'?
	jr	nz,J03d3	;
J03da:	call	J002d		; Wydrukuj znak nowej linii (CR)
	pop	hl		; Odzyskaj adres tekstu
	push	hl		;
	ld	a,h		; Sprawdź parzystość H ($21xx -> C=1 -> limit 32B, $20xx -> C=0)
	rra			;
	ld	b,$00		; Dla $210D: B startuje od 0 (limit $21 = 32 znaki)
	jr	c,J03e7		;
	ld	b,$21		; Dla $2000: B=$21 (po inc b daje $22, omija cp $21 -> bez limitu)
J03e7:	pop	hl		;
	inc	b		;
	ld	a,b		;
	cp	$21		; Osiągnięto limit 32 znaków?
	ret	z		; Tak -> zakończ wydruk
	ld	a,(hl)		; Pobierz kolejny znak
	or	a		; Czy terminator $00?
	ret	z		; Tak -> koniec napisu
	inc	hl		;
	push	hl		;
	rst	10h		; cbas_i
	defw	$0010		; PRINT_CHAR ($0010)
	jr	J03e7		; Następny znak
;
; ----------------------------------------------------------------------------
; J03f7 - Zapisuje kod statusu z A do $2102 i dla wybranych błędów
; wewnętrznych TOS kopiuje komunikat tekstowy do bufora błędu ($210D):
;   A = $81 -> "Supersede (Y/N) ? "
;   A = $4B -> "Wrong data type"
; ----------------------------------------------------------------------------
J03f7:	ld	($2102),a	; Zapisz kod wyniku do $2102 (AF+1)
	and	a		; Brak błędu (0)?
	ret	z		; Tak -> nic nie kopiuj
	cp	$81		; Czy kod pytania o nadpisanie ($81)?
	ld	de,D0415	; "Supersede (Y/N) ? "
	jr	z,J0409		;
	cp	$4B		; Czy kod niezgodnego typu pliku ($4B)?
	ld	de,D0428	; "Wrong data type"
	ret	nz		; Inny kod błędu -> komunikat już przysłała stacja
J0409:	push	hl		; Skopiuj 32 bajty komunikatu do $210D
	ld	hl,$210D	;
	ex	de,hl		;
	ld	bc,$0020	; 32 bajty
	ldir			;
	pop	hl		;
	ret			;
;
D0415:	defb	'Supersede (Y/N) ? '	; Komunikat pytania przed nadpisaniem pliku
	defb	$00			;
D0428:	defb	'Wrong data type'	; Komunikat niezgodnego typu danych przy LOAD
	defb	$00			;
;
; ----------------------------------------------------------------------------
; J0438 / J043e / J0440 - Procedury zgłoszenia błędu do systemu Timex 2068.
;   J0438: Odczytuje kod błędu z głównego ROM TC2068 spod adresu DE (przez
;          LD_A(HL) #007B), używane po przechwyceniu RST 8 w SCANNING/LOOK_VARS.
;   J043e: Zgłasza błąd $0B ("C Nonsense in BASIC").
;   J0440: Ustawia SP na ERR_SP ($5C3D), zapisuje kod błędu A do ERR_NR (iy+0),
;          X_PTR ($5C5F) na CH_ADD (miejsce błędu '?') i skacze do SET_STK (#1354)
;          w głównym ROM TC2068 z wyłączonym shadow ROM.
; ----------------------------------------------------------------------------
J0438:	ex	de,hl		; HL = adres bajtu kodu błędu w ROM TC2068
	rst	10h		; cbas_i
	defw	$007b		; LD_A(HL) ($007B) - pobierz kod błędu do A
	jr	J0440		;
;
J043e:	ld	a,$0B		; Kod $0B = "C Nonsense in BASIC"
J0440:	ld	sp,($5C3D)	; ERR_SP ($5C3D) - odtwórz stos obsługi błędów
	ld	(iy+$00),a	; ERR_NR ($5C3A) = kod błędu
	ld	hl,($5C5D)	; CH_ADD ($5C5D)
	ld	($5C5F),hl	; X_PTR ($5C5F) - zaznacz pozycję błędu składni
	ld	hl,$1354	; SET_STK ($1354 w ROM TC2068) - dalsza obsługa błędu
	push	hl		;
	jp	J0603		; ti_ret (J0603) - wyłącz shadow ROM i przejdź do $1354
;
; ----------------------------------------------------------------------------
; J0454 (putlock_i) - Wysyła cały blok (nagłówek 3B + dane + suma kontrolna 1B)
; przez port #EF i odbiera bajt potwierdzenia ($B0 = OK). Ponawia do 10 razy.
; Wejście:
;   HL = adres bufora danych ($2100 lub $2000)
;   ($212F) = typ bloku ($C0 lub $D0), ($2130) = długość (0 = 256 bajtów)
; Wyjście:
;   Z = 1, A = 0 : transmisja potwierdzona ($B0)
;   Z = 0, A = 3 : przekroczono limit 10 prób lub błąd/timeout transmisji
; ----------------------------------------------------------------------------
J0454:	push	de		; putlock_i (J0454)
	push	bc		;
	push	hl		;
	ld	a,$0A		; Licznik prób = 10
	ld	($2132),a	;
J045c:	ld	hl,$212F	; typ ($212F) - wyślij 3 bajty nagłówka ramki
	ld	b,$03		;
	ld	c,$00		; C = akumulator sumy kontrolnej
	call	J04ed		; Wyślij nagłówek (3 bajty)
	ld	a,($2130)	; Długość bloku (0 oznacza 256 bajtów w djnz)
	ld	b,a		;
	pop	hl		; Odzyskaj adres bufora (pozostawiając na stosie do ew. powtórki)
	push	hl		;
	call	J04ed		; Wyślij dane bloku, sumując bajty w C
	ld	a,c		; Wylicz sumę kontrolną: -C (dopełnienie do 256)
	neg			;
	call	J04e9		; Wyślij 1 bajt sumy kontrolnej
	ld	hl,$2131	; Odbierz 1 bajt potwierdzenia ze stacji do $2131
	call	J0540		;
	ld	a,($2131)	;
	cp	$B0		; Czy stacja odesłała $B0 (OK)?
	jr	nz,J0487	; Nie -> spróbuj ponownie
	xor	a		; Tak -> Z = 1, A = 0
J0483:	pop	hl		;
	pop	bc		;
	pop	de		;
	ret			;
;
J0487:	ld	a,($2132)	; Zmniejsz licznik prób
	dec	a		;
	ld	($2132),a	;
	jr	nz,J045c	; Jeśli próby > 0 -> wyślij blok ponownie
J0490:	ld	a,$03		; Wyjście z błędem transmisji (A = 3, Z = 0)
	and	a		;
	jr	J0483		;
;
; ----------------------------------------------------------------------------
; J0495 (getblock_i) - Odbiera cały blok ze stacji FDD3000 przez port #EF:
; czeka na nagłówek ($C0 lub $D0), odbiera dane do $2100 lub $2000 oraz
; bajt sumy kontrolnej. Jeśli suma wszystkich bajtów mod 256 == 0, odsyła $B0 (OK);
; w przeciwnym razie odsyła $E0 (NACK) i ponawia do 10 razy.
; Wyjście:
;   Z = 1 : odebrano poprawnie (A = $B0)
;   Z = 0, A = 4 : błąd sumy po 10 próbach (lub A = 3 przy timeout)
; ----------------------------------------------------------------------------
J0495:	push	de		; getblock_i (J0495)
	push	bc		;
	push	hl		;
	ld	a,$0A		; Licznik prób = 10
	ld	($2132),a	;
J049d:	ld	hl,$212F	; typ ($212F) - odbierz 3 bajty nagłówka ramki
	ld	b,$03		;
	ld	c,$00		; C = suma kontrolna
	call	J0542		; Odbierz 3 bajty nagłówka
	ld	a,($212F)	;
	cp	$C0		; Czy to blok komendy ($C0)?
	jr	z,J04b4		;
	cp	$D0		; Czy to blok danych ($D0)?
	jr	z,J04b9		;
	jr	J049d		; Nieznany typ nagłówka -> czekaj na poprawny nagłówek
;
J04b4:	ld	hl,$2100	; mod ($2100) - docelowy bufor dla bloku $C0
	jr	J04bc		;
;
J04b9:	ld	hl,$2000	; bufdat ($2000) - docelowy bufor dla bloku $D0
J04bc:	ld	a,($2130)	; Długość bloku
	ld	b,a		;
	call	J0542		; Odbierz B bajtów danych
	ld	hl,$2131	; Odbierz 1 bajt sumy kontrolnej
	call	J0540		;
	ld	a,c		; Całkowita suma (nagłówek + dane + suma) powinna dać 0
	and	a		;
	jr	z,J04e2		; Suma == 0 -> blok poprawny, wyślij $B0
	ld	a,($2132)	; Błąd sumy kontrolnej -> zmniejsz licznik prób
	dec	a		;
	ld	($2132),a	;
	jr	z,J04dd		; Wyczerpano 10 prób -> błąd A = 4
	ld	a,$E0		; Wyślij NACK ($E0) i poproś o retransmisję
	call	J04e9		;
	jr	J049d		;
;
J04dd:	ld	a,$04		; A = 4, Z = 0 (przekroczono limit błędów sumy)
	and	a		;
	jr	J0483		;
;
J04e2:	ld	a,$B0		; Wyślij ACK ($B0) i wróć z flagą Z = 1 (z J04e9)
	call	J04e9		;
	jr	J0483		;
;
; ----------------------------------------------------------------------------
; J04e9 / J04ed - Niskopoziomowe nadawanie bajtów przez port #EF (protokół 4-bitowy).
;   J04e9: Wysyła pojedynczy bajt z rejestru A.
;   J04ed: Wysyła B bajtów począwszy od adresu HL, dodając je do sumy kontrolnej C.
; Protokół wysłania 1 bajtu (młodszy półbajt E, potem starszy półbajt D):
;   1. Wystawia na #EF młodszy półbajt (bity 6-7 = 0), czeka na $40 (FLAG_LOW).
;   2. Wystawia młodszy półbajt | $80 (FLAG_SEND), czeka na $C0 (FLAG_HI).
;   3. Wystawia starszy półbajt | $80, zdejmuje bit 7 i czeka aż linie opadną do 0.
; Timeout którejkolwiek pętli (256 odczytów) zeruje port #EF i wraca z A = 3.
; ----------------------------------------------------------------------------
J04e9:	ld	b,$01		; Wyślij 1 bajt z A
	jr	J04ee		;
;
J04ed:	ld	a,(hl)		; Pobierz kolejny bajt z (HL)
J04ee:	ld	d,a		;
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
	ld	bc,$00c0	; B = 0 (256 iteracji timeout), C = maska handshake ($C0)
J0503:	in	a,($EF)		; Czekaj aż stacja wystawi bit 6 ($40)
	and	c		;
	cp	$40		;
	jr	z,J050e		;
	djnz	J0503		;
	jr	J0531		; Timeout!
;
J050e:	ld	a,e		; Wystaw młodszy półbajt z bitem 7 ($80)
	or	$80		;
	out	($EF),a		;
	ld	b,$00		; Timeout = 256 iteracji
J0515:	in	a,($EF)		; Czekaj na odpowiedź stacji ($C0)
	and	c		;
	cp	$C0		;
	jr	z,J0520		;
	djnz	J0515		;
	jr	J0531		; Timeout!
;
J0520:	ld	a,d		; Wystaw starszy półbajt z bitem 7 ($80), po czym go zdejmij
	or	$80		;
	out	($EF),a		;
	ld	a,d		;
	out	($EF),a		;
	ld	b,$00		; Timeout = 256 iteracji
J052a:	in	a,($EF)		; Czekaj aż obie linie uzgadniania opadną do 0
	and	c		;
	jr	z,J053a		; Odebrano oba półbajty -> sukces dla tego bajtu
	djnz	J052a		;
J0531:	ld	a,$00		; Timeout transmisji: wyzeruj port #EF, oczyść stos i wyjdź błędem (J0490)
	out	($EF),a		;
	pop	bc		;
	pop	hl		;
	jp	J0490		;
;
J053a:	pop	bc		; Odzyskaj B (licznik bajtów) i C (sumę kontrolną)
	inc	hl		; Następny bajt bufora
	djnz	J04ed		;
	xor	a		; Z = 1, A = 0
	ret			;
;
; ----------------------------------------------------------------------------
; J0540 / J0542 - Niskopoziomowy odbiór bajtów z portu #EF (protokół 4-bitowy).
;   J0540: Odbiera 1 bajt pod adres HL.
;   J0542: Odbiera B bajtów pod adres HL, dodając je do sumy kontrolnej C.
; Protokół odbioru 1 bajtu:
;   1. Wystawia $40 (bit 6), czeka aż stacja wystawi $80 (bit 7) i czyta
;      młodszy półbajt do E.
;   2. Wystawia $C0 (bity 6+7), czeka aż stacja wyzeruje bit 7 (stan $00)
;      i czyta starszy półbajt do D.
;   3. Zeruje flagi na porcie #EF, składa bajt (D<<4 | E), zapisuje do (HL).
; ----------------------------------------------------------------------------
J0540:	ld	b,$01		; Odbierz 1 bajt pod (HL)
J0542:	push	bc		; Zachowaj B i C
	ld	a,$40		; Zgłoś gotowość do odbioru młodszego półbajtu ($40)
	out	($EF),a		;
	ld	bc,$00c0	; B = 0 (256 prób), C = maska handshake ($C0)
J054a:	in	a,($EF)		; Odczytaj port #EF
	ld	e,a		; E = odczyt z młodszym półbajtem na bitach 0-3
	and	c		;
	cp	$80		; Czy stacja wystawiła bit 7 ($80)?
	jr	z,J0556		;
	djnz	J054a		;
	jr	J0531		; Timeout!
;
J0556:	ld	a,$C0		; Potwierdź odbiór 1. półbajtu wystawiając $C0
	out	($EF),a		;
	ld	b,$00		;
J055c:	in	a,($EF)		; Odczytaj port #EF
	ld	d,a		; D = odczyt ze starszym półbajtem na bitach 0-3
	and	c		;
	jr	z,J0566		; Czy stacja zdjęła flagę (bity handshake == 0)?
	djnz	J055c		;
	jr	J0531		; Timeout!
;
J0566:	out	($EF),a		; A ma wyzerowane bity 6-7 -> wyzeruj linie na #EF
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
	djnz	J0542		; Odbierz kolejny bajt
	xor	a		; Z = 1, A = 0
	ret			;
;
; ----------------------------------------------------------------------------
; J057d - Główna procedura startowa po resecie (#0000) dla Timex 2068.
;   1. Ustawia biały border (7), zeruje port #FF (tryb ekranu) i port #F4 (MMU).
;   2. Zeruje $E000 bajtów od $2000 do $FFFF (RAM interfejsu i RAM komputera).
;   3. Ustawia rejestr przerwań I = $3F.
;   4. Inicjalizuje wektory error_proc ($213B = J008f) i return_proc ($213D = J06d2).
;   5. Skacze do J0eb0 (nawiązanie łączności ze stacją i inicjalizacja BASIC).
; ----------------------------------------------------------------------------
J057d:	ld	a,$07		; Biały kolor ramki (border 7)
	out	($FE),a		;
	xor	a		; A = 0
	out	($FF),a		; Wyzeruj rejestr sterujący Timex #FF (256x192, INT ON)
	out	($F4),a		; Wyzeruj rejestr MMU Timex #F4 (standardowe mapowanie pamięci)
	ld	de,$2001	; Wyzeruj pamięć od $2000 do $FFFF ($E000 bajtów: RAM interfejsu + RAM)
	ld	hl,$2000	;
	ld	(hl),a		;
	ld	bc,$E000	;
	ldir			;
	ld	a,$3F		; Domyślna wartość rejestru przerwań I = $3F
	ld	i,a		;
	ld	hl,J008f	; error_proc ($213B) = J008f
	ld	($213B),hl	;
	ld	hl,J06d2	; return_proc ($213D) = J06d2
	ld	($213D),hl	;
	jp	J0eb0		; Przejdź do komunikacji startowej ze stacją FDD3000
;
; ----------------------------------------------------------------------------
; J05a5 - Szablon trampoliny kopiowanej pod $658C w RAM (przez J0ef6), aby po
; zakończeniu inicjalizacji w głównym ROM TC2068 włączyć shadow ROM i skoczyć
; do J0f10 (sprawdzenie i autostart pliku "START").
; ----------------------------------------------------------------------------
J05a5:	ld	hl,J0f10	; Adres docelowy w shadow ROM (autostart "START")
	push	hl		; (J0008 przy ustawionym bicie 0 w $213A wróci przez RET pod J0f10)
	jp	J0008		; Włącz shadow ROM przez #0008
;
; ----------------------------------------------------------------------------
; D05ac / D05AF - Łańcuchy używane do autostartu pliku "START":
;   D05ac (9 B) : token LOAD ($EF) + '*"START"' (wpisywane do E_LINE w J0f10)
;   D05AF (6 B) : 'START"' (pierwsze 5 znaków 'START' wysyłane jako nazwa pliku)
; ----------------------------------------------------------------------------
D05ac:	defb	$EF		; Token LOAD
	defb	'*"'		;
D05AF:	defb	'START"'	;
;
; ############ NIE ZMIENIAĆ ADRESÓW! ############
; Stałe adresy wyjściowe i publiczna tablica skoków (API) shadow ROM TOS.
; Skok pod $0603 lub $0604 wyłącza sprzętowo shadow ROM i wraca do ROM/RAM TC2068.
	ORG	$0603
J0603:	ei			; ti_ret (J0603) - włącz przerwania i wyłącz shadow ROM
J0604:	ret			; ti_ret_noei (J0604) - wyłącz shadow ROM bez EI
;
; >>>>>>>>>>>>   TABLICA SKOKÓW (API TOS pod #0605)   <<<<<<<<<<<<
	jp	J037e		; #0605 putdat_i   : Wyślij blok danych z bufdat ($2000), dł. w A
	jp	J034d		; #0608 putcom_i   : Wyślij komendę ($2100-$210C), rejestry = parametry
	jp	J0395		; #060B getheader_i: Odbierz blok komendy ($C0 -> C=1) lub danych ($D0 -> C=0)
	jp	J0454		; #060E putlock_i  : Wyślij ramkę z bufora HL z potwierdzeniem ACK
	jp	J0495		; #0611 getblock_i : Odbierz ramkę do $2100/$2000 z weryfikacją sumy
	jp	J0d7f		; #0614 getrec_i   : Odczytaj rekord z otwartego kanału ($212E)
	jp	J0daa		; #0617 rdmem_i    : Odczytaj blok prolen ($2145) bajtów do prostr ($2147)
	jp	J0b2b		; #061A wrmem_i    : Zapisz blok prolen ($2145) bajtów spod prostr ($2147)
	jp	J0305		; #061D cbas_i     : Wywołaj procedurę głównego ROM TC2068 (defw addr)
	jp	J0a3c		; #0620 savep_i    : Zapisz plik na dysk (nagłówek + dane)
	jp	J0cac		; #0623 loadp_i    : Wczytaj plik z dysku (nagłówek + dane)
	jp	J067e		; #0626 interact_i : Pętla obsługi komunikatów / dialogu ze stacją
; ############ ###################### ############
;
; ----------------------------------------------------------------------------
; J0629 / J0632 - Zwalnia istniejącą zmienną tekstową lub tablicową w obszarze
; VARS BASIC-u za pomocą procedury RECLAIM_2 ($1750 w ROM TC2068).
; J0629 sprawdza bit 7 tmp_2 ($2136) - jeśli 1, zmienna nie istniała wcześniej.
; ----------------------------------------------------------------------------
J0629:	ld	a,($2136)	; tmp_2 ($2136)
	bit	7,a		; Bit 7 = 1 oznacza nowo tworzoną zmienną (brak starej)
	ret	nz		;
	ld	hl,($2149)	; txt_addr ($2149) - adres istniejącej zmiennej
J0632:	bit	7,(iy+$01)	; W trybie SYNTAX nic nie modyfikuj w pamięci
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
	rst	10h		; cbas_i
	defw	$1750		; RECLAIM_2 ($1750 w ROM TC2068) - usuń BC bajtów spod HL
	ret			;
;
; ----------------------------------------------------------------------------
; J0644 / J064c - Bezpieczne wywołanie LOOK_VARS ($2C70) z głównego ROM TC2068
; w celu odnalezienia zmiennej BASIC-u (używane w INPUT *, SAVE DATA, LOAD DATA).
; Ustawia bit 4 w system_flags ($213A), zachowuje flagi (C=1 jeśli brak) i HL.
; ----------------------------------------------------------------------------
J0644:	ld	hl,$213a	; system_flags ($213A)
	set	4,(hl)		; Oznacz trwanie LOOK_VARS
	rst	10h		; cbas_i
	defw	$2C70		; LOOK_VARS ($2C70 w ROM TC2068)
J064c:	res	4,(hl)		; Skasuj flagę LOOK_VARS (bit 4) i CBAS (bit 0)
	res	0,(hl)		;
	pop	hl		; Zdejmij zapamiętane HL (z J0039)
	ex	(sp),hl		; Na stosie zostaje HL, a do HL trafia adres powrotu
	push	af		; Zachowaj flagi zwrócone przez LOOK_VARS
	ld	de,J064c	; Sprawdź, czy powrót nastąpił normalnie pod J064c
	ex	de,hl		;
	and	a		;
	sbc	hl,de		;
	jp	nz,J0438	; Inny adres -> w LOOK_VARS wystąpił RST 8 (DE = adres błędu)
	pop	af		; Odtwórz flagi i HL z LOOK_VARS
	pop	hl		;
	ret			;
;
; ----------------------------------------------------------------------------
; J0660 / J0663 / J0666 - Pobiera string ze stosu kalkulatora (STK_FETCH #2FAF)
; i kopiuje go (maks. 64 znaki = $40) do bufdat ($2000) lub pod HL (J0666),
; dopisując na końcu bajt zerowy ($00).
; Wyjście: A, B = długość łańcucha + 1 (wliczając końcowe $00); DE = koniec.
; ----------------------------------------------------------------------------
J0660:	rst	10h		; cbas_i
	defw	$2FAF		; STK_FETCH ($2FAF w ROM TC2068) - zwraca DE=adres, BC=długość
J0663:	ld	hl,$2000	; bufdat ($2000)
J0666:	push	hl		; Zachowaj adres docelowy bufora
	and	a		;
	ld	hl,$0040	; Maksymalna długość = 64 znaki ($40)
	sbc	hl,bc		;
	pop	hl		;
	jr	c,J0678		; Jeśli BC > 64 -> zapisz samo $00
	ld	a,b		; Czy BC == 0 (pusty string)?
	or	c		;
	jr	z,J0678		; Tak -> zapisz samo $00
	ex	de,hl		; HL = źródło, DE = bufor docelowy
	ldir			; Skopiuj BC bajtów
	ex	de,hl		; HL = adres za skopiowanym tekstem
J0678:	ld	(hl),$00	; Dopisz terminator $00
	inc	hl		;
	inc	a		; A = długość + 1
	ld	b,a		; Zwróć długość całkowitą także w B
	ret			;
;
; ----------------------------------------------------------------------------
; J067e (interact_i) - Pętla interakcji ze stacją FDD3000 podczas wykonywania
; komendy TOS. Odbiera bloki odpowiedzi ze stacji:
;   - $80: koniec wykonania komendy -> powrót (w $2102 jest kod wyniku/błędu)
;   - $81: wydrukuj komunikat z bufdat ($2000) i od razu odeślij LAST_K ($91)
;   - $82: wydrukuj komunikat z bufdat, czekaj na ENTER (port $BF, bit 0),
;          po czym odeślij LAST_K ($91)
;   - $83: wydrukuj komunikat z bufdat, czekaj na puszczenie klawiszy ($02B0),
;          wczytaj nowy klawisz (J0013), wydrukuj go i odeślij jako $91
; ----------------------------------------------------------------------------
J067e:	call	J0395		; interact_i (J067e) -> getheader_i (J0395)
	jr	nc,J067e	; Jeśli odebrano blok danych ($D0), czekaj na blok komendy ($C0)
	ld	a,($2100)	; mod ($2100) - sprawdź kod odpowiedzi ze stacji
	cp	$80		; $80 = zakończenie operacji
	ret	z		;
	cp	$83		; $83 = wydrukuj + czekaj na dowolny klawisz + echo znaku
	jr	z,J06a7		;
	cp	$82		; $82 = wydrukuj + czekaj na ENTER
	jr	z,J069a		;
	cp	$81		; $81 = wydrukuj i natychmiast odeślij LAST_K
	jr	nz,J067e	; Inny kod -> odbieraj dalej
	call	J06c7		; Wypisz tekst z bufdat ($2000)
	jr	J06ba		; Odeślij $91
;
J069a:	call	J06c7		; Wypisz tekst z bufdat ($2000)
J069d:	ld	a,$BF		; Półwiersz ENTER..H (bit 0 = ENTER)
	in	a,($FE)		;
	bit	0,a		;
	jr	nz,J069d	; Czekaj na wciśnięcie ENTER
	jr	J06ba		; Odeślij odpowiedź $91
;
J06a7:	call	J06c7		; Wypisz tekst z bufdat ($2000)
J06aa:	rst	10h		; cbas_i
	defw	$02b0		; KEYBOARD ($02B0 w ROM TC2068) - czekaj aż klawiatura będzie pusta
	inc	de		; DE = $FFFF oznacza brak wciśniętego klawisza (inc de -> 0)
	ld	a,d		;
	or	e		;
	jr	nz,J06aa	; Nadal coś wciśnięte -> czekaj
J06b2:	call	J0013		; read_key (J0013) - wczytaj nowy klawisz
	jr	z,J06b2		;
	rst	10h		; cbas_i
	defw	$0010		; PRINT_CHAR ($0010) - wyświetl wybrany znak
J06ba:	ld	a,$91		; Kod odpowiedzi dla stacji: przesłanie znaku z klawiatury
	ld	($2100),a	; mod ($2100)
	ld	a,($5C08)	; LAST_K ($5C08)
	call	J034d		; putcom_i (J034d)
	jr	J067e		; Wróć do oczekiwania na kolejny komunikat / $80
;
; ----------------------------------------------------------------------------
; J06c7 - Drukuje komunikat znajdujący się w buforze bufdat ($2000).
; ----------------------------------------------------------------------------
J06c7:	ld	hl,$2000	; bufdat ($2000)
	call	J03c1		; print_message (J03c1)
	ret			;
;
; ----------------------------------------------------------------------------
; J06ce - Wyjście po wykonaniu rozkazu TOS: skacze pod wektor return_proc
; ($213D), który domyślnie wskazuje na J06d2.
; ----------------------------------------------------------------------------
J06ce:	ld	hl,($213D)	; return_proc ($213D) - domyślnie J06d2
	jp	(hl)		;
;
; ----------------------------------------------------------------------------
; J06d2 / J06d5 - Domyślna procedura powrotu do BASIC-u po wykonaniu komendy TOS.
;   J06d2: Najpierw wywołuje interact_i (J067e), potem przechodzi do J06d5.
;   J06d5: 1. Otwiera kanał 2 (górny ekran, #1230).
;          2. W trybie bezpośrednim (bit 7 PPC == 1) drukuje CR.
;          3. Jeśli NMIADD_HI ($5CB1) != 0, zapisuje kod błędu ($2102) pod
;             NMIADD_LO ($5CB0) i kończy bez wyświetlania komunikatu błędu.
;          4. Jeśli ($2102) == 0 -> kończy przez J070a (ERR_NR=$FF, STMT_RET $1AB9).
;          5. Jeśli ($2102) != 0 -> drukuje dwa odstępy, komunikat błędu z $210D,
;             kolejne dwa odstępy i zgłasza błąd $0B w BASIC-u (J043e).
; ----------------------------------------------------------------------------
J06d2:	call	J067e		; interact_i (J067e)
J06d5:	ld	a,$02		; Kanał 2 (górny ekran)
	rst	10h		; cbas_i
	defw	$1230		; CHAN_OPEN ($1230 w ROM TC2068)
	bit	7,(iy+$0C)	; Czy tryb bezpośredni (wysoki bajt PPC >= $80)?
	jr	z,J06e3		; Nie -> w programie nie dodawaj CR
	call	J002d		; Wydrukuj CR
J06e3:	ld	a,($2102)	; Pobierz kod wyniku/błędu TOS z $2102
	ld	b,a		;
	ld	a,($5CB1)	; NMIADD_HI ($5CB1) - flaga cichego odbioru kodu błędu
	cp	$00		; Czy NMIADD_HI == 0?
	ld	a,b		; A = kod błędu
	jr	nz,J0707	; NMIADD_HI != 0 -> zapisz kod błędu do $5CB0 i wyjdź bez komunikatu
	or	a		; Czy brak błędu (A == 0)?
	jr	z,J070a		; Tak -> czyste wyjście do STMT_RET ($1AB9)
	call	J002d		; Błąd -> dwie puste linie, tekst z $210D, dwie puste linie
	call	J002d		;
	ld	hl,$210D	; Tekst komunikatu błędu ($210D)
	call	J03c1		; print_message (J03c1)
	call	J002d		;
	call	J002d		;
	jp	J043e		; Przerwij BASIC błędem $0B
;
J0707:	ld	($5CB0),a	; NMIADD_LO ($5CB0) - przekaż kod błędu TOS programowi
J070a:	ld	(iy+$00),$FF	; ERR_NR = $FF (brak błędu)
	ld	hl,$1AB9	; STMT_RET ($1AB9 w ROM TC2068) - kontynuuj wykonywanie BASIC
	push	hl		;
	jp	J0603		; ti_ret (J0603) - wyłącz shadow ROM i skocz do $1AB9
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu CAT * ["maska"] (adres #0715 z tablicy D0264).
;   - Jeśli tmp_1 ($2134) == 0 (brak maski): wysyła komendę $0B (pełny katalog).
;   - Jeśli tmp_1 != 0 (podano maskę): kopiuje maskę do bufdat, wysyła putdat_i
;     i komendę $0C (katalog filtrowany).
; ----------------------------------------------------------------------------
	ld	a,($2134)	; tmp_1 ($2134)
	or	a		;
	ld	a,$0B		; Komenda $0B = CAT bez maski
	jr	z,J0725		;
	call	J0660		; Pobierz string maski do bufdat ($2000)
	call	J037e		; putdat_i (J037e) - wyślij maskę do stacji
	ld	a,$0C		; Komenda $0C = CAT z maską
J0725:	ld	($2100),a	; mod ($2100) - wspólne wysyłanie komendy bez argumentów
	jp	J034d		; putcom_i (J034d)
;
; ----------------------------------------------------------------------------
; J072b - Zapytanie stacji o status otwartego kanału (komenda $13).
; Pobiera numer kanału z tmp_1 ($2134), zapisuje w chan ($212E), wysyła
; komendę $13 i oczekuje bloku odpowiedzi ($C0).
; Wyjście: flagi z $2101 (Z=1 jeśli kanał poprawnie odpytany, w bufdat opis
; kanału: $2004 = tryb sekw./swob., $200C = długość rekordu).
; ----------------------------------------------------------------------------
J072b:	ld	a,$13		; Komenda $13 = pobranie statusu kanału
	ld	($2100),a	; mod ($2100)
	ld	a,($2134)	; tmp_1 ($2134)
	ld	($212E),a	; chan ($212E)
	call	J034d		; putcom_i (J034d)
J0739:	call	J0395		; getheader_i (J0395)
	jr	nc,J0739	; Czekaj na blok komendy ($C0)
	ret			;
;
; ----------------------------------------------------------------------------
; J073f - Pomocnicze wyjście awaryjne z procedur kanałowych do return_proc ($213D).
; ----------------------------------------------------------------------------
J073f:	ld	hl,J06ce	; Skok do return_proc ($213D) przez J06ce
	ex	(sp),hl		;
	ret			;
;
; ----------------------------------------------------------------------------
; Obsługa rozkazu PRINT * #nr; expr$ [;AT rec] (adres #0744 z tablicy D0264).
;   1. Odpytuje kanał (J072b). W razie błędu kanału przerywa przez J073f.
;   2. Sprawdza $2004:
;      - != 0 (plik sekwencyjny): wymaga rec_num == 0 (bez AT), kopiuje string
;        do bufdat i wysyła dokładnie tyle bajtów ile ma string.
;      - == 0 (plik o dostępie swobodnym 'R'): pobiera długość rekordu z $200C,
;        wypełnia resztę rekordu spacjami ($20) i wysyła stałą długość rekordu.
;   3. Wysyła dane (putdat_i) i komendę $0F (zapis rekordu na kanał B przy DE=rec_num).
; ----------------------------------------------------------------------------
	call	J072b		; Pobierz status kanału
	jr	nz,J073f	; Błąd kanału -> wyjście
	ld	a,($2004)	; $2004: 0 = dostęp swobodny, !=0 = sekwencyjny
	or	a		;
	jr	z,J0771		; Dostęp swobodny -> użyj stałej długości rekordu ($200C)
	ld	hl,($214B)	; rec_num ($214B) - dla pliku sekwencyjnego AT niedozwolone
	ld	a,h		;
	or	l		;
	jr	nz,J073f	; Jeśli rec_num != 0 -> przerwij
	call	J077b		; Wypełnij bufdat spacjami i skopiuj string ze stosu
	jr	nc,J073f	; Pusty string -> nic nie zapisuj
	ld	($214B),bc	; rec_num ($214B)
	ld	a,c		; A = faktyczna długość stringu (do 256 -> 0)
J0760:	call	J037e		; putdat_i (J037e) - wyślij A bajtów z bufdat ($2000)
	ld	c,$00		;
	ld	a,($2134)	; tmp_1 ($2134) -> B = numer kanału
	ld	b,a		;
	ld	de,($214B)	; rec_num ($214B) -> DE = numer rekordu (lub dł.)
	ld	a,$0F		; Komenda $0F = zapis rekordu na kanał
	jr	J0725		; Wyślij komendę
;
J0771:	ld	a,($200C)	; $200C - zadeklarowana długość rekordu
	push	af		;
	call	J077b		; Wypełnij bufdat spacjami i skopiuj string (dopełniony spacjami)
	pop	af		; A = długość rekordu z kanału
	jr	J0760		;
;
; ----------------------------------------------------------------------------
; J077b - Wypełnia cały bufor bufdat ($2000, 256 bajtów) spacjami ($20),
; pobiera string ze stosu kalkulatora (STK_FETCH #2FAF) i kopiuje maksymalnie
; 256 bajtów na początek bufdat ($2000).
; Wyjście:
;   Carry = 0 : string był pusty (BC == 0)
;   Carry = 1 : skopiowano BC bajtów (1..256) do bufdat ($2000)
; ----------------------------------------------------------------------------
J077b:	ld	hl,$2000	; bufdat ($2000)
	ld	b,$00		; 256 bajtów
J0780:	ld	(hl),$20	; Wypełnij spacjami ($20)
	inc	hl		;
	djnz	J0780		;
	rst	10h		; cbas_i
	defw	$2FAF		; STK_FETCH ($2FAF w ROM TC2068) - DE=adres, BC=długość
	ld	a,b		; Czy długość == 0?
	or	c		;
	jr	nz,J078d	; Nie -> kopiuj
	ret			; Pusty string -> powrót z C = 0
;
J078d:	ld	a,b		; Jeśli długość >= 256, przytnij do 256 ($0100)
	or	a		;
	jr	z,J0794		;
	ld	bc,$0100	;
J0794:	push	bc		;
	ld	hl,$2000	; bufdat ($2000)
	ex	de,hl		; HL = źródło, DE = $2000
	ldir			; Skopiuj BC bajtów
	pop	bc		; Zwróć skopiowaną długość w BC
	scf			; C = 1 (dane gotowe)
	ret			;
;
; ----------------------------------------------------------------------------
; J079e (kod $1E w D00da) - Kompletna obsługa rozkazu INPUT * #nr; var$ [;AT rec].
; Zastępuje standardowy przepływ J00cd (stąd $00, $0000 za $FE w D0264):
;   1. Wyszukuje zmienną w VARS za pomocą LOOK_VARS (J0644). Obsługuje zarówno
;      istniejącą prostą zmienną tekstową, jak i tworzenie nowej.
;   2. Sprawdza typ zmiennej (prosty string: bity 6-5 w C == %01 = $40).
;   3. Parsuje opcjonalne ';AT rec_num' (J018b) i zdejmuje 16 bajtów ($10)
;      ze stosu ROM TC2068 (J032f -> obsługa SYNTAX/RUN).
;   4. W trybie RUN odpytuje kanał (J072b), wczytuje rekord przez getrec_i (J0d7f)
;      (dla pliku sekwencyjnego C = ($2155)-1, czyli domyślnie $FF = 255),
;      usuwa starą wartość zmiennej (J0629), rezerwuje nowe miejsce przez
;      MAKE_ROOM (J0816) i zapisuje odczytany ciąg w VARS BASIC-u.
; ----------------------------------------------------------------------------
J079e:	call	J0644		; LOOK_VARS ($2C70) - znajdź zmienną pod CH_ADD
	ld	a,(hl)		;
	jr	nc,J07b6	; C=0 -> zmienna już istnieje w VARS
	cp	$61		; C=1 -> nowa zmienna; sprawdź pierwszy znak nazwy
	jr	c,J07aa		;
	sub	$20		; Zamień małą literę na wielką
J07aa:	or	$80		; Bit 7 = 1 oznacza nowo tworzoną zmienną (brak starej)
	ld	b,a		;
	inc	hl		; Sprawdź, czy drugi znak nazwy to '$'
	ld	a,(hl)		;
	cp	$24		; '$'
	jp	nz,J043e	; Nie -> niepoprawna nazwa zmiennej tekstowej
	dec	hl		; Cofnij na pierwszy znak nazwy
	ld	a,b		;
J07b6:	ld	($2136),a	; tmp_2 ($2136) - zachowaj kod nazwy (bit 7: 0=istniała, 1=nowa)
	ld	($2149),hl	; txt_addr ($2149) - zachowaj adres zmiennej w VARS
	bit	7,(hl)		; Jeśli zmienna istniała, sprawdź czy jest jednoliterowa
	jr	z,J07c8		;
	inc	hl		;
	inc	hl		;
	inc	hl		;
	ld	a,(hl)		;
	dec	a		;
	jp	nz,J043e	;
J07c8:	ld	a,c		; C z LOOK_VARS: bity 6-5 muszą wynosić %01 ($40) = prosty string
	and	$60		;
	cp	$40		;
	jp	nz,J043e	; Błąd typu zmiennej (liczba lub tablica)
	call	J018b		; Parsuj opcjonalne '; AT nr_rekordu' -> rec_num ($214B)
	ld	b,$10		; Usuń 16 bajtów ramek stosu ROM (i obsłuż tryb SYNTAX -> $1B4A)
	call	J032f		;
	; --- Poniższy kod wykonuje się wyłącznie w trybie RUN ---
	ld	hl,J06d5	; Ustaw adres powrotu po wykonaniu na J06d5 (obsługa wyniku/błędu)
	push	hl		;
	call	J072b		; Odpytaj status kanału (komenda $13)
	ret	nz		; Błąd kanału -> powrót do J06d5
	ld	a,($2004)	; $2004: 0 = dostęp swobodny, !=0 = sekwencyjny
	or	a		;
	jr	nz,J080c	; Plik sekwencyjny -> J080c
	ld	de,($214B)	; Plik swobodny: DE = rec_num, C = 0
	ld	c,$00		;
J07ec:	call	J0d7f		; getrec_i (J0d7f) - pobierz rekord do bufdat ($2000), BC = dł.
	push	bc		; Zachowaj długość odczytanych danych
	call	J0629		; Usuń poprzednią wartość zmiennej z VARS (jeśli istniała)
	pop	bc		;
	call	J0816		; Zarezerwuj BC + 3 bajty przed E_LINE ($5C59) przez MAKE_ROOM
	ld	a,($2136)	; tmp_2 ($2136) - zapisz nagłówek nowej zmiennej w VARS
	and	$7F		; Wyczyść bit 7, zostaw kod nazwy zmiennej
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
J080c:	ld	de,$0000	; Dla pliku sekwencyjnego: DE = 0
	ld	a,($2155)	; Maks. długość odczytu = ($2155) - 1 (domyślnie $FF = 255)
	dec	a		;
	ld	c,a		;
	jr	J07ec		;
;
; ----------------------------------------------------------------------------
; J0816 - Rezerwuje (BC + 3) bajtów wolnego miejsca na końcu obszaru zmiennych
; BASIC-u (tuż przed E_LINE $5C59) za pomocą MAKE_ROOM ($12BB w ROM TC2068).
; Wejście: BC = długość samych danych zmiennej.
; Wyjście: HL = początek zarezerwowanego bloku, BC = oryginalne BC.
; ----------------------------------------------------------------------------
J0816:	push	bc		; Zachowaj długość danych BC
	ld	a,c		; BC = BC + 3 (na nagłówek zmiennej: nazwa + 2B długości)
	add	a,$03		;
	ld	c,a		;
	jr	nc,J081e	;
	inc	b		;
J081e:	ld	hl,($5C59)	; E_LINE ($5C59)
	dec	hl		; Wstaw miejsce przed znacznikiem końca VARS ($80)
	push	hl		;
	rst	10h		; cbas_i
	defw	$12BB		; MAKE_ROOM ($12BB w ROM TC2068) - robi miejsce o wielkości BC
	pop	hl		; Odzyskaj adres początku zarezerwowanego miejsca (E_LINE - 1)
	pop	bc		; Odzyskaj długość danych BC
	ret			;
;
