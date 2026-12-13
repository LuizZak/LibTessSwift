//
//  MemPool.swift
//  Pods
//
//  Created by Luiz Fernando Silva on 15/04/17.
//
//

struct MemPool: BitwiseCopyable {
    var buffer: UnsafeMutableBufferPointer<UInt8>
    var size: Int
}

func poolAlloc(userData: UnsafeMutableRawPointer?, size: Int) -> UnsafeMutableRawPointer? {
    guard let userData = userData else {
        print("Missing pool allocator's MemPool parameter")
        return nil
    }

    let pool = userData.assumingMemoryBound(to: MemPool.self)

    let size = (size + 0x7) & ~0x7

    if pool.pointee.size + size < pool.pointee.buffer.count {
        let ptr = pool.pointee.buffer.baseAddress! + pool.pointee.size
        pool.pointee.size += size

        return UnsafeMutableRawPointer(ptr)
    }

    print("out of mem: \(pool.pointee.size + size) < \(pool.pointee.buffer.count)!\n")

    return nil
}

func poolFree(userData: UnsafeMutableRawPointer?, ptr: UnsafeMutableRawPointer) {
    // Not used
}
