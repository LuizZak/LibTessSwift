//
//  FileReader.swift
//  LogParser
//
//  Created by Luiz Fernando Silva on 10/01/17.
//  Copyright © 2017 Luiz Fernando Silva. All rights reserved.
//

import Foundation
import MiniLexer

enum StreamReaderError: Error {
    case couldNotLoad
}

/// File reader fit for reading from files with a high capacity output.
/// Provides no buffering of data (i.e. cannot peek).
final class FileReader {
    var fileContents: String
    let lexer: Lexer

    var isEndOfStream: Bool {
        return lexer.isEof()
    }

    init(fileUrl: URL) throws {
        let data = try Data(contentsOf: fileUrl)

        guard let string = String(data: data, encoding: .utf8) else {
            throw StreamReaderError.couldNotLoad
        }

        fileContents = string
        lexer = Lexer(input: fileContents)
    }

    init(string: String) {
        fileContents = string
        lexer = Lexer(input: fileContents)
    }

    func readLine() -> String? {
        guard !isEndOfStream else {
            return nil
        }

        let line = lexer.consume(until: "\n")
        _=lexer.safeAdvance()

        return String(line)
    }
}
