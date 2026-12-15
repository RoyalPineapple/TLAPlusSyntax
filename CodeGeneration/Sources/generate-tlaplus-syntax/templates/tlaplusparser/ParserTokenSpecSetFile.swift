//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from TLAPlusSyntax 604.0.0.
//
//===----------------------------------------------------------------------===//

import SyntaxSupport
import Utils

func tokenCaseMatch(
  _ enumCaseCallName: String,
  experimentalFeature: ExperimentalFeature?
) -> String {
  var whereClause = ""
  if let feature = experimentalFeature {
    whereClause += "where experimentalFeatures.contains(.\(feature.token))"
  }
  return "case TokenSpec(.\(enumCaseCallName))\(whereClause): self = .\(enumCaseCallName)"
}

let parserTokenSpecSetFile = SourceFile {
  importTLAPlusSyntax(accessLevel: .public)

  for layoutNode in SYNTAX_NODES.compactMap(\.layoutNode) {
    for child in layoutNode.children {
      if case let .token(choices, _, _) = child.kind, choices.count > 1 {
        Decl("extension \(layoutNode.kind.syntaxType)") {
          Decl(
            """
            @_spi(Diagnostics)
            public enum \(child.tokenSpecSetType): TokenSpecSet
            """
          ) {
            for choice in choices {
              switch choice {
              case .keyword(let keyword):
                ("""
                \(keyword.spec.apiAttributes)\
                case \(keyword.spec.enumCaseDeclName)
                """)
              case .token(let token):
                "case \(token.spec.enumCaseDeclName)"
              }
            }

            Decl(
              "init?(lexeme: Lexer.Lexeme, experimentalFeatures: Parser.ExperimentalFeatures)"
            ) {
              Switch("PrepareForKeywordMatch(lexeme)") {
                for choice in choices {
                  switch choice {
                  case .keyword(let keyword):
                    tokenCaseMatch(
                      keyword.spec.enumCaseCallName,
                      experimentalFeature: keyword.spec.experimentalFeature
                    )
                  case .token(let token):
                    tokenCaseMatch(
                      token.spec.enumCaseCallName,
                      experimentalFeature: token.spec.experimentalFeature
                    )
                  }
                }
                Case("default: return nil")
              }
            }

            Decl("public init?(token: TokenSyntax)") {
              Switch("token") {
                for choice in choices {
                  Case(
                    "case TokenSpec(.\(choice.enumCaseCallName)): self = .\(choice.enumCaseCallName)"
                  )
                }
                Case("default: return nil")
              }
            }

            Decl("var spec: TokenSpec") {
              Switch("self") {
                for choice in choices {
                  switch choice {
                  case .keyword(let keyword):
                    let caseName = keyword.spec.enumCaseCallName
                    Case("case .\(caseName): return .keyword(.\(caseName))")
                  case .token(let token):
                    let caseName = token.spec.enumCaseCallName
                    Case("case .\(caseName): return .\(caseName)")
                  }
                }
              }
            }

            Decl(
              """
              /// Returns a token that satisfies the `TokenSpec` of this case.
              ///
              /// If the token kind of this spec has variable text, e.g. for an identifier, this returns a token with empty text.
              @_spi(Diagnostics)
              public var tokenSyntax: TokenSyntax
              """
            ) {
              Switch("self") {
                for choice in choices {
                  switch choice {
                  case .keyword(let keyword):
                    let caseName = keyword.spec.enumCaseCallName
                    Case("case .\(caseName): return .keyword(.\(caseName))")
                  case .token(let token):
                    let caseName = token.spec.enumCaseCallName
                    if token.spec.text != nil {
                      Case("case .\(caseName): return .\(caseName)Token()")
                    } else {
                      Case(#"case .\#(caseName): return .\#(caseName)("")"#)
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
