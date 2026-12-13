//
//  FileReader.swift
//  LogParser
//
//  Created by Luiz Fernando Silva on 10/01/17.
//  Copyright © 2017 Luiz Fernando Silva. All rights reserved.
//

import Foundation
import MiniLexer

extension Lexer {
    convenience init(fileUrl: URL) throws {
        let data = try Data(contentsOf: fileUrl)

        guard let string = String(data: data, encoding: .utf8) else {
            throw StreamReaderError.couldNotLoad
        }

        self.init(input: string)
    }

    func readLine() -> String? {
        guard !isEof() else {
            return nil
        }

        let line = consume(until: "\n")
        _=safeAdvance()

        return String(line)
    }
}

enum StreamReaderError: Error {
    case couldNotLoad
}
