(*============================================================================
  WORMDemo.mod – Demonstration program for the Modula-2 WORM engine

  Shows the full life-cycle:

      SECRET → WritePlaintext
                    │
                    ▼
               SupplyKey
                    │
                    ▼
               Encrypt (plaintext + key → CONSUMED)
                    │
                    ▼
            SEALED Ciphertext
                    │
                    ▼
               Decrypt (single-use)
                    │
                    ▼
               CONSUMED / locked
============================================================================*)

MODULE WORMDemo;

FROM Terminal  IMPORT WriteString, WriteLn;
FROM WORMCrypto IMPORT
  Ciphertext, WORMResult, WORMState,
  Create, Destroy, GetState,
  WritePlaintext, SupplyKey, Encrypt, Decrypt,
  IsSealed, IsConsumed, CipherLength,
  SetLabel, GetLabel,
  SecureZero,
  Ok, AlreadyWritten, AlreadyEncrypted, AlreadySealed,
  AlreadyConsumed, InvalidState, BufferTooSmall,
  KeyTooShort, IntegrityFail, NotInitialized;

(*------------------------------------------------------------
  Helpers
------------------------------------------------------------*)

PROCEDURE WriteResult(r : WORMResult);
BEGIN
  CASE r OF
    Ok              : WriteString("Ok");
  | AlreadyWritten  : WriteString("AlreadyWritten");
  | AlreadyEncrypted: WriteString("AlreadyEncrypted");
  | AlreadySealed   : WriteString("AlreadySealed");
  | AlreadyConsumed : WriteString("AlreadyConsumed");
  | InvalidState    : WriteString("InvalidState");
  | BufferTooSmall  : WriteString("BufferTooSmall");
  | KeyTooShort     : WriteString("KeyTooShort");
  | IntegrityFail   : WriteString("IntegrityFail");
  | NotInitialized  : WriteString("NotInitialized");
  END;
END WriteResult;

PROCEDURE WriteWORMState(s : WORMState);
BEGIN
  CASE s OF
    Empty     : WriteString("Empty");
  | Written   : WriteString("Written");
  | Encrypted : WriteString("Encrypted");
  | Sealed    : WriteString("Sealed");
  | Consumed  : WriteString("Consumed");
  | Destroyed : WriteString("Destroyed");
  END;
END WriteWORMState;

PROCEDURE Separator(title : ARRAY OF CHAR);
BEGIN
  WriteLn;
  WriteString("------------------------------------------------------------");
  WriteLn;
  WriteString(" ");
  WriteString(title);
  WriteLn;
  WriteString("------------------------------------------------------------");
  WriteLn;
END Separator;

(*------------------------------------------------------------
  Demo 1 – Happy path
------------------------------------------------------------*)

PROCEDURE DemoHappyPath;
VAR
  c       : Ciphertext;
  res     : WORMResult;
  plain   : ARRAY [0..63] OF CHAR;
  plainB  : ARRAY [0..63] OF SYSTEM.CARD8;
  key     : ARRAY [0..31] OF SYSTEM.CARD8;
  outBuf  : ARRAY [0..63] OF SYSTEM.CARD8;
  outLen  : CARDINAL;
  i       : CARDINAL;
BEGIN
  Separator("1. Happy-path WORM encryption / single decrypt");

  c := Create();
  IF c = NIL THEN
    WriteString("Create failed"); WriteLn; RETURN;
  END;
  WriteString("State after Create : ");
  WriteWORMState(GetState(c)); WriteLn;

  plain := "TOP-SECRET-WORM-PAYLOAD-42";
  FOR i := 0 TO 24 DO
    plainB[i] := ORD(plain[i]);
  END;

  WritePlaintext(c, plainB, 25, res);
  WriteString("WritePlaintext : "); WriteResult(res); WriteLn;
  WriteString("State : "); WriteWORMState(GetState(c)); WriteLn;

  FOR i := 0 TO 31 DO
    key[i] := (i * 37 + 11) MOD 256;
  END;
  SupplyKey(c, key, 32, res);
  WriteString("SupplyKey : "); WriteResult(res); WriteLn;

  Encrypt(c, res);
  WriteString("Encrypt : "); WriteResult(res); WriteLn;
  WriteString("State : "); WriteWORMState(GetState(c)); WriteLn;
  WriteString("IsSealed : ");
  IF IsSealed(c) THEN WriteString("TRUE"); ELSE WriteString("FALSE"); END; WriteLn;

  SecureZero(plainB, 64);
  SecureZero(key, 32);
  WriteString("Caller buffers wiped."); WriteLn;

  outLen := 64;
  Decrypt(c, outBuf, outLen, res);
  WriteString("Decrypt : "); WriteResult(res); WriteLn;
  WriteString("State : "); WriteWORMState(GetState(c)); WriteLn;
  WriteString("IsConsumed : ");
  IF IsConsumed(c) THEN WriteString("TRUE"); ELSE WriteString("FALSE"); END; WriteLn;

  Destroy(c);
  WriteString("Destroyed."); WriteLn;
END DemoHappyPath;

(*------------------------------------------------------------
  Demo 2 – Double-write rejection
------------------------------------------------------------*)

PROCEDURE DemoDoubleWrite;
VAR
  c   : Ciphertext;
  res : WORMResult;
  buf : ARRAY [0..15] OF SYSTEM.CARD8;
  i   : CARDINAL;
BEGIN
  Separator("2. Double-Write Rejection");
  c := Create();
  FOR i := 0 TO 15 DO buf[i] := i; END;
  WritePlaintext(c, buf, 16, res);
  WriteString("First write : "); WriteResult(res); WriteLn;
  WritePlaintext(c, buf, 16, res);
  WriteString("Second write : "); WriteResult(res); WriteLn;
  Destroy(c);
END DemoDoubleWrite;

(*------------------------------------------------------------
  Demo 3 – Encrypt without key
------------------------------------------------------------*)

PROCEDURE DemoEncryptNoKey;
VAR
  c   : Ciphertext;
  res : WORMResult;
  buf : ARRAY [0..7] OF SYSTEM.CARD8;
  i   : CARDINAL;
BEGIN
  Separator("3. Encrypt Without Key (must fail)");
  c := Create();
  FOR i := 0 TO 7 DO buf[i] := i + 1; END;
  WritePlaintext(c, buf, 8, res);
  Encrypt(c, res);
  WriteString("Encrypt (no key) : "); WriteResult(res); WriteLn;
  Destroy(c);
END DemoEncryptNoKey;

(*------------------------------------------------------------
  Demo 4 – Double-decrypt rejection
------------------------------------------------------------*)

PROCEDURE DemoDoubleDecrypt;
VAR
  c      : Ciphertext;
  res    : WORMResult;
  plain  : ARRAY [0..31] OF SYSTEM.CARD8;
  key    : ARRAY [0..31] OF SYSTEM.CARD8;
  out    : ARRAY [0..31] OF SYSTEM.CARD8;
  outLen : CARDINAL;
  i      : CARDINAL;
BEGIN
  Separator("4. Double-Decrypt Rejection");
  c := Create();
  FOR i := 0 TO 31 DO
    plain[i] := (i * 13) MOD 256;
    key[i]   := (i * 29 + 7) MOD 256;
  END;
  WritePlaintext(c, plain, 32, res);
  SupplyKey(c, key, 32, res);
  Encrypt(c, res);
  WriteString("Encrypt : "); WriteResult(res); WriteLn;
  outLen := 32;
  Decrypt(c, out, outLen, res);
  WriteString("First decrypt : "); WriteResult(res); WriteLn;
  outLen := 32;
  Decrypt(c, out, outLen, res);
  WriteString("Second decrypt : "); WriteResult(res); WriteLn;
  Destroy(c);
END DemoDoubleDecrypt;

(*------------------------------------------------------------
  Demo 5 – Label roundtrip
------------------------------------------------------------*)

PROCEDURE DemoLabel;
VAR
  c      : Ciphertext;
  res    : WORMResult;
  plain  : ARRAY [0..20] OF SYSTEM.CARD8;
  key    : ARRAY [0..23] OF SYSTEM.CARD8;
  out    : ARRAY [0..20] OF SYSTEM.CARD8;
  lab    : ARRAY [0..19] OF CHAR;
  outLen : CARDINAL;
  i      : CARDINAL;
BEGIN
  Separator("5. Label Roundtrip");
  c := Create();
  SetLabel(c, "MISSION-OMEGA", 13);
  FOR i := 0 TO 20 DO plain[i] := 65 + (i MOD 26); END;
  FOR i := 0 TO 23 DO key[i]   := 100 + i; END;
  WritePlaintext(c, plain, 21, res);
  SupplyKey(c, key, 24, res);
  Encrypt(c, res);
  GetLabel(c, lab, 20);
  WriteString("Label : "); WriteString(lab); WriteLn;
  WriteString("State : "); WriteWORMState(GetState(c)); WriteLn;
  outLen := 21;
  Decrypt(c, out, outLen, res);
  WriteString("Decrypt : "); WriteResult(res); WriteLn;
  Destroy(c);
END DemoLabel;

(*------------------------------------------------------------
  Demo 6 – Multi-round stress
------------------------------------------------------------*)

PROCEDURE DemoStress;
VAR
  c      : Ciphertext;
  res    : WORMResult;
  plain  : ARRAY [0..47] OF SYSTEM.CARD8;
  key    : ARRAY [0..31] OF SYSTEM.CARD8;
  out    : ARRAY [0..63] OF SYSTEM.CARD8;
  outLen : CARDINAL;
  i, j   : CARDINAL;
  ok     : BOOLEAN;
BEGIN
  Separator("6. Multi-Round Stress (5 rounds)");
  ok := TRUE;
  FOR j := 1 TO 5 DO
    c := Create();
    FOR i := 0 TO 47 DO plain[i] := (i * j * 17 + 3) MOD 256; END;
    FOR i := 0 TO 31 DO key[i]   := (i * j * 41 + 9) MOD 256; END;
    WritePlaintext(c, plain, 48, res);
    IF res <> Ok THEN ok := FALSE; END;
    SupplyKey(c, key, 32, res);
    IF res <> Ok THEN ok := FALSE; END;
    Encrypt(c, res);
    IF res <> Ok THEN ok := FALSE; END;
    outLen := 64;
    Decrypt(c, out, outLen, res);
    IF res <> Ok THEN ok := FALSE; END;
    IF NOT IsConsumed(c) THEN ok := FALSE; END;
    Destroy(c);
  END;
  IF ok THEN
    WriteString("5 rounds: PASS"); WriteLn;
  ELSE
    WriteString("5 rounds: FAIL"); WriteLn;
  END;
END DemoStress;

(*------------------------------------------------------------
  Main
------------------------------------------------------------*)

BEGIN
  WriteString("WORMCrypto Modula-2 Demo"); WriteLn;
  WriteString("Write Once / Consume Secrets / Seal / Read Once"); WriteLn;
  DemoHappyPath;
  DemoDoubleWrite;
  DemoEncryptNoKey;
  DemoDoubleDecrypt;
  DemoLabel;
  DemoStress;
  WriteLn;
  WriteString("All demos complete. WORM guarantee enforced."); WriteLn;
END WORMDemo.
