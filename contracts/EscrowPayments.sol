// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {EIP712Upgradeable} from "@openzeppelin/contracts-upgradeable/utils/cryptography/EIP712Upgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";

/**
 * @title EscrowPayments
 * @author Tayyaba S.
 * @notice ERC-20 payment processor with 24h escrow with off-chain signature authorization.
 * @custom:version 1.0
 * @dev  Design goals:
 *  - Keeping the design more decentralized and simple as per the requirements.
 *  - No giant on-chain whitelists: authorize payments off-chain via signatures.
 *  - Supports multiple ERC-20 tokens.
 *  - Reentrancy-safe, pauseable and upgradeable.
 */

contract EscrowPayments is
    Initializable,
    EIP712Upgradeable,
    OwnableUpgradeable,
    PausableUpgradeable,
    ReentrancyGuardUpgradeable,
    UUPSUpgradeable
{
    using ECDSA for bytes32;
    using SafeERC20 for IERC20;

    /**
     * @notice Struct to represent a payment.
     * @dev Tracks payment payer, merchant, token, amount, timing and status.
     */
    struct Payment {
        address payer;
        address merchant;
        IERC20 token;
        uint256 amount;
        uint256 createdAt;
        uint256 releaseAt;
        bool isEscrowReleased;
    }

    bytes32 private constant PAYMENT_REQUEST_TYPEHASH =
        keccak256(
            "PaymentRequest(address payer,address merchant,address token,uint256 id,uint256 amount,uint256 expiry,bytes32 salt)"
        );

    /**
     * @notice timelock duration in seconds.
     */
    uint256 public timeLock;

    /**
     * @notice Mapping of payments by their unique ID.
     */

    mapping(uint256 => Payment) public payments;

    /**
     * @notice Mapping of signer addresses approved to sign off-chain messages
     */
    mapping(address => bool) public isSigner;

    /**
     * @notice Mapping of used salts to prevent replay attacks in signature verification
     */
    mapping(bytes32 => bool) public usedSalts;

    /*//////////////////////////////////////////////////////////////
                            Events & Errors
    //////////////////////////////////////////////////////////////*/

    event PaymentReceived(
        uint256 indexed paymentId,
        address indexed payer,
        address indexed merchant,
        address token,
        uint256 amount,
        uint256 createdAt
    );
    event PaymentWithdrawn(
        uint256 indexed paymentId,
        address indexed merchant,
        uint256 amount,
        uint256 when
    );
    event TimeLockAdded(uint256 newTimeLock);
    event SignerAdded(address indexed signer);
    event SignerRemoved(address indexed signer);
    event EmergencyWithdraw(
        address indexed account,
        address indexed _token,
        uint256 amount
    );

    /**
     * @dev Storage gap for future upgrades
     * @custom:oz-upgrades-unsafe-allow state-variable-immutable
     * state-variable-assignment
     */
    uint256[50] private __gap;

    error InvalidInput();
    error InvalidCaller();
    error PaymentAlreadyReleased();
    error SaltAlreadyUsed();
    error SignatureExpired();
    error TooEarlyToClaim();
    error InvalidSigner();

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(
        uint256 _timeLock //timelock duration in number eg: 24 = 24 hours
    ) public initializer {
        if (_timeLock == 0) revert InvalidInput();

        __EIP712_init("EscrowPayments", "1");
        __Ownable_init(msg.sender);
        __Pausable_init();
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();

        timeLock = _timeLock * 1 minutes; //12 minutes = 24 hours for testing purpose
        // timeLock = _timeLock * 1 hours; // for mainnet
    }

    /**
     * @notice Pay using an off-chain portocol-signed PaymentRequest to make sure only protocol authorized calls can be made.
     * @dev Validates backend EIP712 signature and stores payment data on-chain.
     *
     */
    function pay(
        bytes calldata _encodedData,
        bytes memory _signature
    ) external whenNotPaused nonReentrant {
        (
            address merchant,
            address token,
            uint256 id,
            uint256 amount,
            uint256 expiry,
            bytes32 salt
        ) = abi.decode(
                _encodedData,
                (address, address, uint256, uint256, uint256, bytes32)
            );

        if (
            merchant == address(0) ||
            token == address(0) ||
            id == 0 ||
            amount == 0 ||
            expiry == 0 ||
            salt == bytes32(0) ||
            payments[id].createdAt != 0
        ) revert InvalidInput();
        if (usedSalts[salt]) revert SaltAlreadyUsed();

        usedSalts[salt] = true;

        bytes32 digest = _hashTypedDataV4(
            keccak256(
                abi.encode(
                    PAYMENT_REQUEST_TYPEHASH,
                    msg.sender,
                    merchant,
                    token,
                    id,
                    amount,
                    expiry,
                    salt
                )
            )
        );

        address signer = ECDSA.recover(digest, _signature);
        if (!isSigner[signer]) revert InvalidSigner();
        if (block.timestamp > expiry) revert SignatureExpired();

        payments[id] = Payment({
            payer: msg.sender,
            merchant: merchant,
            token: IERC20(token),
            amount: uint256(amount),
            createdAt: block.timestamp,
            releaseAt: block.timestamp + timeLock,
            isEscrowReleased: false
        });

        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);

        emit PaymentReceived(
            id,
            msg.sender,
            merchant,
            token,
            amount,
            block.timestamp
        );
    }

    /*
     * @notice Merchant withdraws funds after the 24-hour timelock.
     */
    function withdraw(uint256 paymentId) external whenNotPaused nonReentrant {
        if (paymentId == 0) revert InvalidInput();

        Payment storage p = payments[paymentId];

        if (p.createdAt == 0) revert InvalidInput();
        if (p.merchant != msg.sender) revert InvalidCaller();
        if (block.timestamp < p.releaseAt) revert TooEarlyToClaim();
        if (p.isEscrowReleased) revert PaymentAlreadyReleased();

        uint256 amount = p.amount;
        p.isEscrowReleased = true;

        p.token.safeTransfer(p.merchant, amount);
        emit PaymentWithdrawn(paymentId, p.merchant, amount, block.timestamp);
    }

    /**
     * @notice Update the timelock period. Only callable by the contract owner.
     * @param _timeLock New timelock duration in seconds.
     */
    function addTimeLock(uint256 _timeLock) external onlyOwner {
        if (_timeLock == 0) revert InvalidInput();

        timeLock = _timeLock * 1 minutes; //12 minutes = 24 hours for testing purpose
        // timeLock = _timeLock * 1 hours; // for mainnet   

        emit TimeLockAdded(_timeLock);
    }

    /**
     * @notice Adds a backend signer. Only callable by the contract owner.
     * @param _signer Address of the signer to be added.
     */
    function addSigner(address _signer) external onlyOwner {
        if (_signer == address(0)) revert InvalidInput();

        isSigner[_signer] = true;
        emit SignerAdded(_signer);
    }

    /**
     * @notice Removes a backend signer. Only callable by the contract owner.
     * @param _signer Address of the signer to be removed.
     */
    function removeSigner(address _signer) external onlyOwner {
        if (_signer == address(0)) revert InvalidInput();
        if (!isSigner[_signer]) revert InvalidInput();

        isSigner[_signer] = false;
        emit SignerRemoved(_signer);
    }

    /**
     * @notice Pauses the contract, preventing certain functions from being executed.
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @notice Unpauses the contract, allowing functions to be executed again.
     */
    function unpause() external onlyOwner {
        _unpause();
    }

    /**
     * @dev Required function for UUPSUpgradeable to restrict upgraded to only owner.
     */
    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {
        require(newImplementation != address(0), "Invalid address");
    }
}
