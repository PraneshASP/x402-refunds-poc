pragma solidity ^0.8.25;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { ECDSA } from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import { EIP712 } from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract BondedEscrow is EIP712 {
    using SafeERC20 for IERC20;

    bytes32 public constant REFUND_CLAIM_TYPEHASH =
        keccak256("RefundClaim(bytes32 requestCommitment,uint256 amount)");

    address public owner;
    IERC20 public immutable token;
    address public immutable sellerAddress;

    uint256 public minBond;
    uint256 public balance;

    mapping(bytes32 => bool) public commitmentSettled;
    event RefundClaimed(bytes32 indexed requestCommitment, address indexed buyer, uint256 amount);
 
    error BelowMinBond();
    error AlreadySettled();
    error InvalidSignature();
    error InvalidAmount();
    error Unauthorized();

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    constructor(
        address _token,
        uint256 _minBond,
        address _sellerAddress
    ) EIP712("BondedEscrow", "1") {
        owner = msg.sender;
        token = IERC20(_token);
        sellerAddress = _sellerAddress;
        minBond = _minBond;

    }

    function deposit(uint256 amount) external onlyOwner {
       token.safeTransferFrom(msg.sender, address(this), amount);
    }

    function withdraw(uint256 amount) external onlyOwner {
        // TODO: allow seller to withdraw - min bond amount should be left in the contract
    } 

    function claimRefund(
        bytes32 requestCommitment,
        uint256 amount,
        bytes calldata signature
    ) external {
        if (commitmentSettled[requestCommitment]) revert AlreadySettled();

        bytes32 structHash = keccak256(abi.encode(
            REFUND_CLAIM_TYPEHASH,
            requestCommitment,
            amount
        ));
        bytes32 digest = _hashTypedDataV4(structHash);
        address recovered = ECDSA.recover(digest, signature);

        require(recovered == sellerAddress, InvalidSignature());
 
        commitmentSettled[requestCommitment] = true;
 
        token.safeTransfer(msg.sender, amount);
        emit RefundClaimed(requestCommitment, msg.sender, amount);
    }


    function isHealthy() external view returns (
        uint256 currentBalance,
        uint256 minimumBond,
        bool healthy
    ) {
        uint256 _balance = token.balanceOf(address(this));
        return (
            _balance,
            minBond,
            _balance >= minBond
        );
    }
}
