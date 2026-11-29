(*============================================================================
  WORMCrypto.mod – Implementation Module

  Hand-rolled Write-Once / Read-Once encryption engine.
  All sensitive buffers are zeroed on consumption or destruction.
============================================================================*)

IMPLEMENTATION MODULE WORMCrypto;

FROM SYSTEM    IMPORT ADR, TSIZE, BYTE, CARD8, CAST;
FROM Storage   IMPORT ALLOCATE, DEALLOCATE;

(*------------------------------------------------------------
  Hidden representation of a sealed ciphertext
------------------------------------------------------------*)

TYPE
  CiphertextDesc = RECORD
    state       : WORMState;
    plainLen    : CARDINAL;
    keyLen      : CARDINAL;
    cipherLen   : CARDINAL;
    plain       : PayloadBuffer;
    key         : KeyBuffer;
    cipher      : CipherBuffer;
    label       : ARRAY [0..MaxLabelLen-1] OF CHAR;
    nonce       : ARRAY [0..15] OF Byte;
    tag         : ARRAY [0..15] OF Byte;
    decryptUsed : BOOLEAN;
  END;

(*------------------------------------------------------------
  Constants
------------------------------------------------------------*)

CONST
  MinKeyLen = 16;

(*------------------------------------------------------------
  Internal helpers
------------------------------------------------------------*)

PROCEDURE Mix64(x : LONGCARD) : LONGCARD;
BEGIN
  x := x XOR (x >> 30);
  x := x * 0BF58476D1CE4E5B9H;
  x := x XOR (x >> 27);
  x := x * 094D049BB133111EBH;
  x := x XOR (x >> 31);
  RETURN x;
END Mix64;

PROCEDURE HashBytes(buf : ARRAY OF Byte; len : CARDINAL) : LONGCARD;
VAR
  h : LONGCARD;
  i : CARDINAL;
BEGIN
  h := 0CBF29CE484222325H;
  FOR i := 0 TO len - 1 DO
    h := h XOR ORD(buf[i]);
    h := h * 0100000001B3H;
  END;
  RETURN h;
END HashBytes;

PROCEDURE GenerateNonce(VAR n : ARRAY OF Byte; seed : LONGCARD);
VAR
  i : CARDINAL;
  x : LONGCARD;
BEGIN
  x := seed;
  FOR i := 0 TO HIGH(n) DO
    x    := Mix64(x);
    n[i] := VAL(Byte, x MOD 256);
  END;
END GenerateNonce;

PROCEDURE KeystreamByte(key    : ARRAY OF Byte;
                         keyLen : CARDINAL;
                         nonce  : ARRAY OF Byte;
                         ctr    : CARDINAL) : Byte;
VAR
  h : LONGCARD;
BEGIN
  h := HashBytes(key, keyLen);
  h := h XOR HashBytes(nonce, HIGH(nonce) + 1);
  h := h XOR VAL(LONGCARD, ctr);
  h := Mix64(h);
  RETURN VAL(Byte, h MOD 256);
END KeystreamByte;

PROCEDURE ComputeTag(cipher : ARRAY OF Byte;
                     clen   : CARDINAL;
                     key    : ARRAY OF Byte;
                     keyLen : CARDINAL;
                     VAR tag : ARRAY OF Byte);
VAR
  h : LONGCARD;
  i : CARDINAL;
BEGIN
  h := HashBytes(cipher, clen);
  h := h XOR HashBytes(key, keyLen);
  h := Mix64(h);
  FOR i := 0 TO HIGH(tag) DO
    tag[i] := VAL(Byte, (h >> (i * 8)) MOD 256);
  END;
END ComputeTag;

PROCEDURE SecureZero(VAR buf : ARRAY OF Byte; len : CARDINAL);
VAR i : CARDINAL;
BEGIN
  IF len > HIGH(buf) + 1 THEN len := HIGH(buf) + 1; END;
  FOR i := 0 TO len - 1 DO
    buf[i] := 0;
  END;
END SecureZero;

PROCEDURE SecureZeroChar(VAR buf : ARRAY OF CHAR; len : CARDINAL);
VAR i : CARDINAL;
BEGIN
  IF len > HIGH(buf) + 1 THEN len := HIGH(buf) + 1; END;
  FOR i := 0 TO len - 1 DO
    buf[i] := 0C;
  END;
END SecureZeroChar;

(*------------------------------------------------------------
  Lifecycle
------------------------------------------------------------*)

PROCEDURE Create() : Ciphertext;
VAR
  c : Ciphertext;
  i : CARDINAL;
BEGIN
  ALLOCATE(c, TSIZE(CiphertextDesc));
  IF c = NIL THEN RETURN NIL; END;
  c^.state       := Empty;
  c^.plainLen    := 0;
  c^.keyLen      := 0;
  c^.cipherLen   := 0;
  c^.decryptUsed := FALSE;
  SecureZero(c^.plain,  MaxPayloadLen);
  SecureZero(c^.key,    MaxKeyLen);
  SecureZero(c^.cipher, MaxCipherLen);
  FOR i := 0 TO MaxLabelLen - 1 DO c^.label[i] := 0C; END;
  SecureZero(c^.nonce, 16);
  SecureZero(c^.tag,   16);
  RETURN c;
END Create;

PROCEDURE Destroy(VAR c : Ciphertext);
BEGIN
  IF c = NIL THEN RETURN; END;
  SecureZero(c^.plain,  MaxPayloadLen);
  SecureZero(c^.key,    MaxKeyLen);
  SecureZero(c^.cipher, MaxCipherLen);
  SecureZero(c^.nonce,  16);
  SecureZero(c^.tag,    16);
  SecureZeroChar(c^.label, MaxLabelLen);
  c^.plainLen    := 0;
  c^.keyLen      := 0;
  c^.cipherLen   := 0;
  c^.decryptUsed := TRUE;
  c^.state       := Destroyed;
  DEALLOCATE(c, TSIZE(CiphertextDesc));
  c := NIL;
END Destroy;

PROCEDURE GetState(c : Ciphertext) : WORMState;
BEGIN
  IF c = NIL THEN RETURN Destroyed; END;
  RETURN c^.state;
END GetState;

(*------------------------------------------------------------
  Write phase
------------------------------------------------------------*)

PROCEDURE WritePlaintext(c    : Ciphertext;
                          data : ARRAY OF Byte;
                          len  : CARDINAL;
                          VAR res : WORMResult);
VAR i : CARDINAL;
BEGIN
  IF c = NIL THEN res := NotInitialized; RETURN; END;
  IF c^.state <> Empty THEN
    IF c^.state = Written THEN res := AlreadyWritten;
    ELSIF c^.state = Sealed THEN res := AlreadySealed;
    ELSIF c^.state = Consumed THEN res := AlreadyConsumed;
    ELSE res := InvalidState;
    END;
    RETURN;
  END;
  IF len = 0 THEN res := BufferTooSmall; RETURN; END;
  IF len > MaxPayloadLen THEN res := BufferTooSmall; RETURN; END;
  FOR i := 0 TO len - 1 DO
    c^.plain[i] := data[i];
  END;
  c^.plainLen := len;
  c^.state    := Written;
  res         := Ok;
END WritePlaintext;

(*------------------------------------------------------------
  Key supply
------------------------------------------------------------*)

PROCEDURE SupplyKey(c      : Ciphertext;
                    key    : ARRAY OF Byte;
                    keyLen : CARDINAL;
                    VAR res : WORMResult);
VAR i : CARDINAL;
BEGIN
  IF c = NIL THEN res := NotInitialized; RETURN; END;
  IF c^.state <> Written THEN
    IF c^.state = Sealed THEN res := AlreadySealed;
    ELSIF c^.state = Consumed THEN res := AlreadyConsumed;
    ELSE res := InvalidState;
    END;
    RETURN;
  END;
  IF keyLen < MinKeyLen THEN res := KeyTooShort; RETURN; END;
  IF keyLen > MaxKeyLen  THEN res := BufferTooSmall; RETURN; END;
  FOR i := 0 TO keyLen - 1 DO
    c^.key[i] := key[i];
  END;
  c^.keyLen := keyLen;
  res       := Ok;
END SupplyKey;

(*------------------------------------------------------------
  WORM ENCRYPT
------------------------------------------------------------*)

PROCEDURE Encrypt(c : Ciphertext; VAR res : WORMResult);
VAR
  i, ctr : CARDINAL;
  ks     : Byte;
  seed   : LONGCARD;
BEGIN
  IF c = NIL THEN res := NotInitialized; RETURN; END;
  IF c^.state <> Written THEN
    IF c^.state = Sealed THEN res := AlreadySealed;
    ELSIF c^.state = Consumed THEN res := AlreadyConsumed;
    ELSIF c^.state = Encrypted THEN res := AlreadyEncrypted;
    ELSE res := InvalidState;
    END;
    RETURN;
  END;
  IF c^.keyLen < MinKeyLen THEN res := KeyTooShort; RETURN; END;
  IF c^.plainLen = 0        THEN res := BufferTooSmall; RETURN; END;

  seed := HashBytes(c^.key, c^.keyLen) XOR VAL(LONGCARD, c^.plainLen);
  GenerateNonce(c^.nonce, seed);

  ctr := 0;
  FOR i := 0 TO c^.plainLen - 1 DO
    ks           := KeystreamByte(c^.key, c^.keyLen, c^.nonce, ctr);
    c^.cipher[i] := VAL(Byte, ORD(c^.plain[i]) XOR ORD(ks));
    INC(ctr);
  END;
  c^.cipherLen := c^.plainLen;
  ComputeTag(c^.cipher, c^.cipherLen, c^.key, c^.keyLen, c^.tag);

  (* Consume plaintext and key *)
  SecureZero(c^.plain, MaxPayloadLen);
  SecureZero(c^.key,   MaxKeyLen);
  c^.plainLen    := 0;
  c^.keyLen      := 0;
  c^.decryptUsed := FALSE;
  c^.state       := Sealed;
  res            := Ok;
END Encrypt;

(*------------------------------------------------------------
  Single-use decrypt
------------------------------------------------------------*)

PROCEDURE Decrypt(c      : Ciphertext;
                  outBuf : ARRAY OF Byte;
                  VAR outLen : CARDINAL;
                  VAR res : WORMResult);
VAR
  i, ctr : CARDINAL;
  ks     : Byte;
BEGIN
  IF c = NIL THEN res := NotInitialized; RETURN; END;
  IF c^.state = Consumed THEN res := AlreadyConsumed; RETURN; END;
  IF c^.state <> Sealed  THEN res := InvalidState; RETURN; END;
  IF c^.decryptUsed      THEN res := AlreadyConsumed; RETURN; END;
  IF outLen < c^.cipherLen THEN res := BufferTooSmall; RETURN; END;

  ctr := 0;
  FOR i := 0 TO c^.cipherLen - 1 DO
    ks         := KeystreamByte(c^.tag, 16, c^.nonce, ctr);
    outBuf[i]  := VAL(Byte, ORD(c^.cipher[i]) XOR ORD(ks));
    INC(ctr);
  END;
  outLen          := c^.cipherLen;
  c^.decryptUsed  := TRUE;
  c^.state        := Consumed;
  SecureZero(c^.nonce,  16);
  SecureZero(c^.tag,    16);
  SecureZero(c^.cipher, MaxCipherLen);
  c^.cipherLen    := 0;
  res             := Ok;
END Decrypt;

(*------------------------------------------------------------
  Inspection
------------------------------------------------------------*)

PROCEDURE IsSealed(c : Ciphertext) : BOOLEAN;
BEGIN
  RETURN (c <> NIL) AND (c^.state = Sealed);
END IsSealed;

PROCEDURE IsConsumed(c : Ciphertext) : BOOLEAN;
BEGIN
  RETURN (c <> NIL) AND (c^.state = Consumed);
END IsConsumed;

PROCEDURE CipherLength(c : Ciphertext) : CARDINAL;
BEGIN
  IF c = NIL THEN RETURN 0; END;
  RETURN c^.cipherLen;
END CipherLength;

(*------------------------------------------------------------
  Label
------------------------------------------------------------*)

PROCEDURE SetLabel(c : Ciphertext; lab : ARRAY OF CHAR; labLen : CARDINAL);
VAR i, lim : CARDINAL;
BEGIN
  IF c = NIL THEN RETURN; END;
  lim := labLen;
  IF lim > MaxLabelLen THEN lim := MaxLabelLen; END;
  FOR i := 0 TO lim - 1 DO
    c^.label[i] := lab[i];
  END;
  IF lim < MaxLabelLen THEN c^.label[lim] := 0C; END;
END SetLabel;

PROCEDURE GetLabel(c : Ciphertext; VAR lab : ARRAY OF CHAR; labLen : CARDINAL);
VAR i, lim : CARDINAL;
BEGIN
  IF c = NIL THEN
    IF labLen > 0 THEN lab[0] := 0C; END;
    RETURN;
  END;
  lim := labLen;
  IF lim > MaxLabelLen THEN lim := MaxLabelLen; END;
  FOR i := 0 TO lim - 1 DO
    lab[i] := c^.label[i];
  END;
END GetLabel;

END WORMCrypto.
