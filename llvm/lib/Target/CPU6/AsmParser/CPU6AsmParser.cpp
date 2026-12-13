//===-- CPU6AsmParser.cpp - Parse CPU6 assembly into MCInsts ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "TargetInfo/CPU6TargetInfo.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringSwitch.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCParser/AsmLexer.h"
#include "llvm/MC/MCParser/MCParsedAsmOperand.h"
#include "llvm/MC/MCParser/MCTargetAsmParser.h"
#include "llvm/MC/MCRegister.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Casting.h"
#include "llvm/Support/MathExtras.h"

using namespace llvm;

namespace {

class CPU6AsmParser : public MCTargetAsmParser {
  AsmLexer &getLexer() { return getParser().getLexer(); }
  SMLoc getLoc() const { return getParser().getTok().getLoc(); }

  bool matchAndEmitInstruction(SMLoc IDLoc, unsigned &Opcode,
                               OperandVector &Operands, MCStreamer &Out,
                               uint64_t &ErrorInfo,
                               bool MatchingInlineAsm) override;

  bool parseRegister(MCRegister &RegNo, SMLoc &StartLoc,
                     SMLoc &EndLoc) override;
  ParseStatus tryParseRegister(MCRegister &RegNo, SMLoc &StartLoc,
                               SMLoc &EndLoc) override;

  bool parseInstruction(ParseInstructionInfo &Info, StringRef Name,
                        SMLoc NameLoc, OperandVector &Operands) override;

// Auto-generated instruction matching functions
#define GET_ASSEMBLER_HEADER
#include "CPU6GenAsmMatcher.inc"

  ParseStatus parseImmediate(OperandVector &Operands);
  ParseStatus parseRegister(OperandVector &Operands);
  ParseStatus parseRegOrImm(OperandVector &Operands);
  ParseStatus parseInner(OperandVector &Operands);
  ParseStatus parseClose(OperandVector &Operands, StringRef Parens);
  ParseStatus parseDirect(OperandVector &Operands);
  ParseStatus parseIndirect(OperandVector &Operands);
  ParseStatus parsePCOffset(OperandVector &Operands);

  bool parseOperand(OperandVector &Operands);

public:
  enum CPU6MatchResultTy {
    Match_Dummy = FIRST_TARGET_MATCH_RESULT_TY,
#define GET_OPERAND_DIAGNOSTIC_TYPES
#include "CPU6GenAsmMatcher.inc"
#undef GET_OPERAND_DIAGNOSTIC_TYPES
  };

  CPU6AsmParser(const MCSubtargetInfo &STI, MCAsmParser &Parser,
                const MCInstrInfo &MII)
      : MCTargetAsmParser(STI, MII) {
    setAvailableFeatures(ComputeAvailableFeatures(STI.getFeatureBits()));
    // A CPU6 word is 16 bits, big-endian like the data layout. The
    // generic .2byte emits a constant in that order and anything else
    // (`.word sym`, `.word sym+1`) as a 2-byte fixup, R_CPU6_16.
    Parser.addAliasForDirective(".word", ".2byte");
  }
};

// CPU6Operand - Instances of this class represent a parsed machine instruction
struct CPU6Operand : public MCParsedAsmOperand {

  enum class KindTy {
    Token,
    Register,
    Immediate,
  } Kind;

  struct RegOp {
    unsigned RegNum;
  };

  struct ImmOp {
    const MCExpr *Val;
  };

  SMLoc StartLoc, EndLoc;
  union {
    StringRef Tok;
    RegOp Reg;
    ImmOp Imm;
  };

  CPU6Operand(KindTy K) : MCParsedAsmOperand(), Kind(K) {}

public:
  bool isToken() const override { return Kind == KindTy::Token; }
  bool isReg() const override { return Kind == KindTy::Register; }
  bool isImm() const override { return Kind == KindTy::Immediate; }
  bool isMem() const override { return false; }

  static bool evaluateConstantImm(const MCExpr *Expr, int32_t &Imm) {
    if (auto CE = dyn_cast<MCConstantExpr>(Expr)) {
      Imm = CE->getValue();
      return true;
    }

    return false;
  }

  bool isConstantImm() const {
    return isImm() && dyn_cast<MCConstantExpr>(getImm());
  }

  template <unsigned N> bool IsUImm() const {
    int32_t Imm;
    if (!isImm())
      return false;
    bool IsConstantImm = evaluateConstantImm(getImm(), Imm);
    return IsConstantImm && isUInt<N>(Imm);
  }

  template <signed N> bool IsSImm() const {
    int32_t Imm;
    if (!isImm())
      return false;
    bool IsConstantImm = evaluateConstantImm(getImm(), Imm);
    return IsConstantImm && isInt<N>(Imm);
  }

  bool isSImm8() { return IsSImm<8>(); }
  bool isSImm16() { return IsSImm<16>(); }
  bool isUImm4() { return IsUImm<4>(); }
  bool isUImm8() { return IsUImm<8>(); }

  // A symbol is not a constant yet. The assembler resolves it later, as a
  // PC-relative branch displacement or a 16-bit absolute address.
  bool isBRTarget() const {
    if (!isImm())
      return false;
    int32_t Imm;
    if (!evaluateConstantImm(getImm(), Imm))
      return true;
    return isInt<8>(Imm);
  }

  bool isPCOff8() const {
    if (!isImm())
      return false;
    int32_t Imm;
    if (!evaluateConstantImm(getImm(), Imm))
      return true;
    return isInt<8>(Imm) || isUInt<8>(Imm);
  }

  bool isAbs16() const {
    if (!isImm())
      return false;
    int32_t Imm;
    if (!evaluateConstantImm(getImm(), Imm))
      return true;
    return isInt<16>(Imm) || isUInt<16>(Imm);
  }

  /// getStartLoc - Gets location of the first token of this operand
  SMLoc getStartLoc() const override { return StartLoc; }
  /// getEndLoc - Gets location of the last token of this operand
  SMLoc getEndLoc() const override { return EndLoc; }

  MCRegister getReg() const override {
    assert(Kind == KindTy::Register && "Invalid type access!");
    return Reg.RegNum;
  }

  const MCExpr *getImm() const {
    assert(Kind == KindTy::Immediate && "Invalid type access!");
    return Imm.Val;
  }

  StringRef getToken() const {
    assert(Kind == KindTy::Token && "Invalid type access!");
    return Tok;
  }

  void print(raw_ostream &OS, const MCAsmInfo &MAI) const override {
    switch (Kind) {
    case KindTy::Immediate:
      MAI.printExpr(OS, *getImm());
      break;
    case KindTy::Register:
      OS << "<register ";
      OS << getReg() << ">";
      break;
    case KindTy::Token:
      OS << "'" << getToken() << "'";
      break;
    }
  }

  static std::unique_ptr<CPU6Operand> createToken(StringRef Str, SMLoc S) {
    auto Op = std::make_unique<CPU6Operand>(KindTy::Token);
    Op->Tok = Str;
    Op->StartLoc = S;
    Op->EndLoc = S;
    return Op;
  }

  static std::unique_ptr<CPU6Operand> createReg(unsigned RegNo, SMLoc S,
                                                SMLoc E) {
    auto Op = std::make_unique<CPU6Operand>(KindTy::Register);
    Op->Reg.RegNum = RegNo;
    Op->StartLoc = S;
    Op->EndLoc = E;
    return Op;
  }

  static std::unique_ptr<CPU6Operand> createImm(const MCExpr *Val, SMLoc S,
                                                SMLoc E) {
    auto Op = std::make_unique<CPU6Operand>(KindTy::Immediate);
    Op->Imm.Val = Val;
    Op->StartLoc = S;
    Op->EndLoc = E;
    return Op;
  }

  void addExpr(MCInst &Inst, const MCExpr *Expr) const {
    assert(Expr && "Expr shouldn't be null!");
    if (auto *CE = dyn_cast<MCConstantExpr>(Expr))
      Inst.addOperand(MCOperand::createImm(CE->getValue()));
    else
      Inst.addOperand(MCOperand::createExpr(Expr));
  }

  // Used by the TableGen Code
  void addRegOperands(MCInst &Inst, unsigned N) const {
    assert(N == 1 && "Invalid number of operands!");
    Inst.addOperand(MCOperand::createReg(getReg()));
  }

  void addImmOperands(MCInst &Inst, unsigned N) const {
    assert(N == 1 && "Invalid number of operands!");
    addExpr(Inst, getImm());
  }
};
} // end anonymous namespace

#define GET_REGISTER_MATCHER
#define GET_MATCHER_IMPLEMENTATION
#include "CPU6GenAsmMatcher.inc"

bool CPU6AsmParser::matchAndEmitInstruction(SMLoc IDLoc, unsigned &Opcode,
                                            OperandVector &Operands,
                                            MCStreamer &Out,
                                            uint64_t &ErrorInfo,
                                            bool MatchingInlineAsm) {

  MCInst Inst;
  SMLoc ErrorLoc;

  auto Result =
      MatchInstructionImpl(Operands, Inst, ErrorInfo, MatchingInlineAsm);

  switch (Result) {
  default:
    break;
  case Match_Success:
    Inst.setLoc(IDLoc);
    Out.emitInstruction(Inst, getSTI());
    return false; // false: matched and emitted
  case Match_MissingFeature:
    return Error(IDLoc, "Instruction use requires an option to be enabled");
  case Match_MnemonicFail:
    return Error(IDLoc, "unrecognized instruction mnemonic");
  case Match_InvalidOperand:
    ErrorLoc = IDLoc;
    if (ErrorInfo != ~0ULL) {
      if (ErrorInfo >= Operands.size())
        return Error(ErrorLoc, "too few operands for instruction");
      ErrorLoc = ((CPU6Operand &)*Operands[ErrorInfo]).getStartLoc();
      if (ErrorLoc == SMLoc())
        ErrorLoc = IDLoc;
    }
    return Error(ErrorLoc, "invalid operand for instruction");
  }
  // An operand diagnostic (the DiagnosticType of an operand class in
  // CPU6InstrInfo.td). ErrorInfo is the operand's index, or ~0ULL when the
  // matcher has none, so it is checked before it indexes Operands.
  if (ErrorInfo != ~0ULL && ErrorInfo >= Operands.size())
    return Error(IDLoc, "too few operands for instruction");
  SMLoc OpLoc = IDLoc;
  if (ErrorInfo != ~0ULL) {
    OpLoc = ((CPU6Operand &)*Operands[ErrorInfo]).getStartLoc();
    if (!OpLoc.isValid())
      OpLoc = IDLoc;
  }

  switch (Result) {
  case Match_InvalidUImm4:
    return Error(OpLoc, "unsigned 4 bit integer must be between 0 and 15");
  case Match_InvalidUImm8:
    return Error(OpLoc, "unsigned 8 bit integer must be between 0 and 255");
  case Match_InvalidSImm8:
    return Error(OpLoc, "signed 8 bit integer must be between -128 and 127");
  case Match_InvalidSImm16:
    return Error(OpLoc,
                 "signed 16 bit integer must be between -32768 and 32767");
  case Match_InvalidBRTarget:
    return Error(OpLoc, "branch target out of range for an 8-bit displacement");
  case Match_InvalidPCOff8:
    return Error(OpLoc, "PC-relative displacement out of range");
  case Match_InvalidAbs16:
    return Error(OpLoc, "absolute address does not fit in 16 bits");
  case Match_InvalidGPRNoA:
    return Error(OpLoc, "A cannot be the base register here; use B, X, Y, Z, "
                        "S, C or P");
  default:
    // A diagnostic type added to the .td without a message here.
    return Error(OpLoc, "invalid operand for instruction");
  }
}

// The MCTargetAsmParser register hooks: parseRegister reports an error,
// tryParseRegister does not. parseRegister(OperandVector &) below parses an
// instruction's register operand.
bool CPU6AsmParser::parseRegister(MCRegister &RegNo, SMLoc &StartLoc,
                                  SMLoc &EndLoc) {
  if (!tryParseRegister(RegNo, StartLoc, EndLoc).isSuccess())
    return Error(StartLoc, "invalid register name");
  return false;
}

// The generic parser's register hook: .cfi_offset X, -2 and the like.
ParseStatus CPU6AsmParser::tryParseRegister(MCRegister &RegNo, SMLoc &StartLoc,
                                            SMLoc &EndLoc) {
  const AsmToken &Tok = getParser().getTok();
  StartLoc = Tok.getLoc();
  EndLoc = Tok.getEndLoc();
  RegNo = MCRegister();
  if (Tok.isNot(AsmToken::Identifier))
    return ParseStatus::NoMatch;

  StringRef Name = Tok.getIdentifier();
  RegNo = MatchRegisterName(Name);
  if (!RegNo)
    return ParseStatus::NoMatch;
  getParser().Lex(); // Eat the identifier token
  return ParseStatus::Success;
}

ParseStatus CPU6AsmParser::parseRegister(OperandVector &Operands) {
  MCRegister Reg;
  SMLoc S, E;
  if (!tryParseRegister(Reg, S, E).isSuccess())
    return ParseStatus::NoMatch;
  Operands.push_back(CPU6Operand::createReg(Reg.id(), S, E));
  return ParseStatus::Success;
}

// A number, a label, or an expression such as lbl+2. The instruction's
// operand class decides whether that expression is a branch displacement
// or an absolute address.
ParseStatus CPU6AsmParser::parseImmediate(OperandVector &Operands) {
  SMLoc S = getLoc();
  SMLoc E;
  const MCExpr *Res;

  switch (getLexer().getKind()) {
  default:
    return ParseStatus::NoMatch;
  case AsmToken::Hash:
  case AsmToken::Minus:
  case AsmToken::Plus:
  case AsmToken::Dot:
  case AsmToken::Identifier:
  case AsmToken::Integer:
  case AsmToken::String:
    if (getParser().parseExpression(Res, E))
      return ParseStatus::Failure;
    break;
  }

  Operands.push_back(CPU6Operand::createImm(Res, S, E));

  return ParseStatus::Success;
}

ParseStatus CPU6AsmParser::parseRegOrImm(OperandVector &Operands) {
  ParseStatus R = parseRegister(Operands);
  if (!R.isNoMatch())
    return R;
  return parseImmediate(Operands);
}

// What sits inside an operand's parentheses: a register or an expression.
ParseStatus CPU6AsmParser::parseInner(OperandVector &Operands) {
  ParseStatus R = parseRegOrImm(Operands);
  if (R.isNoMatch())
    return Error(getLoc(), "expected a register or an expression");
  return R;
}

// The ")" or "))" that closes an operand, as one token for the matcher.
ParseStatus CPU6AsmParser::parseClose(OperandVector &Operands,
                                      StringRef Parens) {
  SMLoc Loc = getLoc();
  for (size_t I = 0; I != Parens.size(); ++I) {
    if (getLexer().isNot(AsmToken::RParen))
      return Error(getLoc(), "expected ')'");
    getParser().Lex();
  }
  Operands.push_back(CPU6Operand::createToken(Parens, Loc));
  return ParseStatus::Success;
}

// (x): a register or an expression in one pair of parentheses.
ParseStatus CPU6AsmParser::parseDirect(OperandVector &Operands) {
  if (getLexer().isNot(AsmToken::LParen) ||
      getLexer().peekTok().is(AsmToken::LParen))
    return ParseStatus::NoMatch;
  Operands.push_back(CPU6Operand::createToken("(", getLoc()));
  getParser().Lex(); // '('
  if (ParseStatus R = parseInner(Operands); !R.isSuccess())
    return R;
  return parseClose(Operands, ")");
}

// ((x)) or ((x),disp): a direct operand nested in another pair.
ParseStatus CPU6AsmParser::parseIndirect(OperandVector &Operands) {
  if (getLexer().isNot(AsmToken::LParen) ||
      getLexer().peekTok().isNot(AsmToken::LParen))
    return ParseStatus::NoMatch;
  Operands.push_back(CPU6Operand::createToken("((", getLoc()));
  getParser().Lex(); // '('
  getParser().Lex(); // '('
  if (ParseStatus R = parseInner(Operands); !R.isSuccess())
    return R;
  if (getLexer().isNot(AsmToken::RParen) ||
      getLexer().peekTok().isNot(AsmToken::Comma))
    return parseClose(Operands, "))");
  if (ParseStatus R = parseClose(Operands, ")"); !R.isSuccess())
    return R;
  getParser().Lex(); // ','
  ParseStatus R = parseImmediate(Operands);
  if (R.isNoMatch())
    return Error(getLoc(), "expected a displacement");
  if (!R.isSuccess())
    return R;
  return parseClose(Operands, ")");
}

// (PC),disp or ((PC),disp): a PC-relative operand. The displacement is the
// last operand of the instruction.
ParseStatus CPU6AsmParser::parsePCOffset(OperandVector &Operands) {
  SMLoc Start = getLoc();
  if (getLexer().isNot(AsmToken::LParen))
    return ParseStatus::NoMatch;
  AsmToken Buf[4];
  ArrayRef<AsmToken> Next(Buf, getLexer().peekTokens(Buf));
  bool Outer = !Next.empty() && Next.front().is(AsmToken::LParen);
  Next = Next.drop_front(Outer);
  if (Next.size() < 3 || Next[0].isNot(AsmToken::Identifier) ||
      Next[0].getString() != "PC" || Next[1].isNot(AsmToken::RParen) ||
      Next[2].isNot(AsmToken::Comma))
    return ParseStatus::NoMatch;
  // '(', the outer '(', PC, ')' and ','.
  for (unsigned I = 0, N = 4 + Outer; I != N; ++I)
    getLexer().Lex();
  Operands.push_back(CPU6Operand::createToken(Outer ? "((PC)" : "(PC)", Start));

  if (ParseStatus R = parseInner(Operands); !R.isSuccess())
    return R;
  if (Outer)
    if (ParseStatus R = parseClose(Operands, ")"); !R.isSuccess())
      return R;
  if (getLexer().isNot(AsmToken::EndOfStatement))
    return Error(getLoc(), "unexpected token, expected end of line");
  return ParseStatus::Success;
}

// One operand, in any of its forms. A form that does not match leaves the
// lexer where it was. A Failure has already reported its error.
bool CPU6AsmParser::parseOperand(OperandVector &Operands) {
  using ParseFn = ParseStatus (CPU6AsmParser::*)(OperandVector &);
  for (ParseFn Parse :
       {&CPU6AsmParser::parseRegOrImm, &CPU6AsmParser::parsePCOffset,
        &CPU6AsmParser::parseIndirect, &CPU6AsmParser::parseDirect}) {
    ParseStatus R = (this->*Parse)(Operands);
    if (!R.isNoMatch())
      return R.isFailure();
  }
  return Error(getLoc(), "unknown operand");
}

// full instruction parsing logic
bool CPU6AsmParser::parseInstruction(ParseInstructionInfo &Info, StringRef Name,
                                     SMLoc NameLoc, OperandVector &Operands) {

  // First operand is token for instruction
  Operands.push_back(CPU6Operand::createToken(Name, NameLoc));

  // If there are no more operands, finish
  if (getLexer().is(AsmToken::EndOfStatement)) {
    getParser().Lex(); // Consume the EndOfStatement.
    return false;
  }

  // Parse first operand
  if (parseOperand(Operands))
    return true;

  // Parse until end of statement, consuming commas between operands
  while (getLexer().is(AsmToken::Comma)) {
    // Consume comma token
    getLexer().Lex();

    // Parse next operand
    if (parseOperand(Operands))
      return true;
  }

  // Toss an error if we get get anything other than an endofstatment token
  // after operands
  if (getLexer().isNot(AsmToken::EndOfStatement)) {
    SMLoc Loc = getLexer().getLoc();
    getParser().eatToEndOfStatement();
    return Error(Loc, "unexpected token, expected end of line");
  }

  getParser().Lex(); // Consume the EndOfStatement.
  return false;
}

extern "C" void LLVMInitializeCPU6AsmParser() {
  RegisterMCAsmParser<CPU6AsmParser> X(getTheCPU6Target());
}