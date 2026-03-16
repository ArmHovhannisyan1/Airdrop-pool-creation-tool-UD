// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

interface IErrors {
    error InvalidToken();
    error InvalidTotal();
    error InvalidAPA();
    error AmountExceedsTotal();
    error PoolIsClosed();
    error AlreadyClaimed();
    error PoolEmpty();
}
