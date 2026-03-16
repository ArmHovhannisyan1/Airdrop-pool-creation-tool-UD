// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {AirdropConfig} from "./AirdropConfig.sol";
import {IErrors} from "./IErrors.sol";

contract AirdropPool is ReentrancyGuard, IErrors {
    using SafeERC20 for IERC20;
    IERC20 public immutable token;
    uint256 public totalQuantity;
    address public immutable OWNER;
    uint256 public amountPerAddress;
    bool public isActive = true;

    mapping(address => bool) public isClaimed;

    uint256 public constant BASE_FEE = 39e6;

    address public constant FEE_RECIPIENT = AirdropConfig.FEE_RECIPIENT_ADDRESS;
    IERC20 public constant USDT = IERC20(AirdropConfig.USDT_ADDRESS);

    event PoolCreated(address indexed owner, address poolAddress, address token, uint256 totalQuantity);
    event Claimed(address indexed user, uint256 amount);
    event PoolClosed(uint256 remainingAmount);

    constructor(IERC20 _token, uint256 _totalQuantity, uint256 _amountPerAddress, address owner) {
        if (address(_token) == address(0)) revert InvalidToken();
        if (_totalQuantity == 0) revert InvalidTotal();
        if (_amountPerAddress == 0) revert InvalidAPA();
        if (_amountPerAddress > _totalQuantity) revert AmountExceedsTotal();

        OWNER = owner;
        USDT.safeTransferFrom(owner, FEE_RECIPIENT, BASE_FEE);
        _token.safeTransferFrom(owner, address(this), _totalQuantity);

        token = _token;
        totalQuantity = _totalQuantity;
        amountPerAddress = _amountPerAddress;
        emit PoolCreated(owner, address(this), address(token), totalQuantity);
    }

    function claim() public nonReentrant {
        if (!isActive) revert PoolIsClosed();
        if (isClaimed[msg.sender]) revert AlreadyClaimed();
        if (totalQuantity < amountPerAddress) revert PoolEmpty();

        isClaimed[msg.sender] = true;

        totalQuantity -= amountPerAddress;
        token.safeTransfer(msg.sender, amountPerAddress);
        emit Claimed(msg.sender, amountPerAddress);
    }

    modifier onlyOwner() {
        _onlyOwner();
        _;
    }

    function _onlyOwner() internal view {
        require(msg.sender == OWNER, "Only owner!!");
    }

    function closePool() public onlyOwner {
        uint256 balance = IERC20(token).balanceOf(address(this));
        isActive = false;
        totalQuantity = 0;
        if (balance > 0) token.safeTransfer(OWNER, balance);

        emit PoolClosed(balance);
    }
}
