// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {Test} from "forge-std/Test.sol";
import {BondedEscrow} from "../src/BondedEscrow.sol";

contract MockERC20 {
    mapping(address => uint256) public balanceOf;

    constructor() {
        balanceOf[msg.sender] += 10000e6;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }
}

contract BondedEscrowTest is Test {
    BondedEscrow public pool;
    MockERC20 public token;

    address public owner = address(0x1);
    address public sellerSigner;
    uint256 public sellerSignerPk = 0x1234;
    address public buyer = address(0x2);

    uint256 constant MIN_BOND = 1e6;
    uint256 constant MAX_DAILY_PAYOUT = 1000e6;

    function setUp() public {
        sellerSigner = vm.addr(sellerSignerPk);

        vm.startPrank(owner);

        token = new MockERC20();
        pool = new BondedEscrow(
            address(token),
            MIN_BOND,
            sellerSigner
        );

        token.mint(owner, 10e6);
        token.transfer(address(pool), 10e6);
        pool.deposit(10e6);

        vm.stopPrank();
    }

    function testClaimRefund_ValidSignature() public {
        vm.chainId(84532);

        bytes32 requestCommitment = 0xb0918c6d565af739c0ec86baeb53898ab3a97aa644114abb28e091993664a7a5;
        uint256 refundAmount = 1000;

        bytes32 domainSeparator = keccak256(abi.encode(
            keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
            keccak256("BondedEscrow"),
            keccak256("1"),
            block.chainid,
            address(pool)
        ));

        bytes32 structHash = keccak256(abi.encode(
            pool.REFUND_CLAIM_TYPEHASH(),
            requestCommitment,
            refundAmount
        ));

        bytes32 digest = keccak256(abi.encodePacked(
            "\x19\x01",
            domainSeparator,
            structHash
        ));

        (uint8 v, bytes32 r, bytes32 s) = vm.sign(sellerSignerPk, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        uint256 balanceBefore = token.balanceOf(buyer);

        vm.prank(buyer);
        pool.claimRefund(requestCommitment, refundAmount, signature);

        uint256 balanceAfter = token.balanceOf(buyer);
        assertEq(balanceAfter - balanceBefore, refundAmount, "Buyer should receive refund");
        assertTrue(pool.settledByCommitment(requestCommitment), "Commitment should be settled");
    }

    function testClaimRefund_InvalidSignature() public {
        vm.chainId(84532);

        bytes32 requestCommitment = 0xb0918c6d565af739c0ec86baeb53898ab3a97aa644114abb28e091993664a7a5;
        uint256 refundAmount = 1000;

        uint256 wrongPk = 0x9999;
        bytes32 domainSeparator = keccak256(abi.encode(
            keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
            keccak256("BondedEscrow"),
            keccak256("1"),
            block.chainid,
            address(pool)
        ));

        bytes32 structHash = keccak256(abi.encode(
            pool.REFUND_CLAIM_TYPEHASH(),
            requestCommitment,
            refundAmount
        ));

        bytes32 digest = keccak256(abi.encodePacked(
            "\x19\x01",
            domainSeparator,
            structHash
        ));

        (uint8 v, bytes32 r, bytes32 s) = vm.sign(wrongPk, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        vm.prank(buyer);
        vm.expectRevert(BondedEscrow.InvalidSignature.selector);
        pool.claimRefund(requestCommitment, refundAmount, signature);
    }

    function testClaimRefund_AlreadySettled() public {
        vm.chainId(84532);

        bytes32 requestCommitment = 0xb0918c6d565af739c0ec86baeb53898ab3a97aa644114abb28e091993664a7a5;
        uint256 refundAmount = 1000;

        bytes32 domainSeparator = keccak256(abi.encode(
            keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
            keccak256("BondedEscrow"),
            keccak256("1"),
            block.chainid,
            address(pool)
        ));

        bytes32 structHash = keccak256(abi.encode(
            pool.REFUND_CLAIM_TYPEHASH(),
            requestCommitment,
            refundAmount
        ));

        bytes32 digest = keccak256(abi.encodePacked(
            "\x19\x01",
            domainSeparator,
            structHash
        ));

        (uint8 v, bytes32 r, bytes32 s) = vm.sign(sellerSignerPk, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        vm.prank(buyer);
        pool.claimRefund(requestCommitment, refundAmount, signature);

        vm.prank(buyer);
        vm.expectRevert(BondedEscrow.AlreadySettled.selector);
        pool.claimRefund(requestCommitment, refundAmount, signature);
    }

}
