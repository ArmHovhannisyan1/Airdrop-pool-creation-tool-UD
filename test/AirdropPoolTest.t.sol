// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {Test} from "forge-std/Test.sol";
import {AirdropPool} from "../src/AirdropPool.sol";
import {ERC20Mock} from "./mocks/MockUSDT.sol";
import {console} from "forge-std/console.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {AirdropConfig} from "../src/AirdropConfig.sol";
import {IErrors} from "../src/IErrors.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";

contract AirdropPoolTest is Test, IErrors {
    AirdropPool public pool;
    address public feeRecipient;

    address public user = makeAddr("user");
    ERC20Mock public usdt;
    ERC20Mock public token;

    uint256 public constant TOTAL_QUANTITY = 10000;
    uint256 public constant AMOUNT_PER_ADDRESS = 1000;
    uint256 public constant USDT_MINT = 1000e6;

    function setUp() external {
        user = makeAddr("user");
        feeRecipient = AirdropConfig.FEE_RECIPIENT_ADDRESS;

        ERC20Mock mock = new ERC20Mock();
        token = new ERC20Mock();
        // for overwriting the bytecode at a specific address.
        vm.etch(AirdropConfig.USDT_ADDRESS, address(mock).code);
        usdt = ERC20Mock(AirdropConfig.USDT_ADDRESS);
        ERC20Mock(AirdropConfig.USDT_ADDRESS).mint(user, USDT_MINT);
        token.mint(user, TOTAL_QUANTITY);
    }

    modifier poolCreation() {
        _poolCreation();
        _;
    }

    function _poolCreation() internal {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max); // 2^256 - 1. Since 0 is uint256 so max num is 2^256-1.
        token.approve(predicted, type(uint256).max);
        pool = new AirdropPool{salt: salt}(IERC20(address(token)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
    }

    function testDeployCreatesPool() public poolCreation {
        assertEq(token.balanceOf(address(pool)), TOTAL_QUANTITY);
        vm.stopPrank();
    }

    function testFeeIsCollected() public poolCreation {
        assertEq(usdt.balanceOf(feeRecipient), pool.BASE_FEE());
        vm.stopPrank();
    }

    function testClaimDistributesTokens() public poolCreation {
        uint256 oldBalance = IERC20(token).balanceOf(user);
        pool.claim();
        vm.stopPrank();
        uint256 newBalance = IERC20(token).balanceOf(user);
        assertEq(newBalance, pool.amountPerAddress() + oldBalance);
    }

    function testCannotClaimTwice() public poolCreation {
        pool.claim();
        vm.expectRevert();
        pool.claim();
    }

    function testClosePool() public poolCreation {
        uint256 oldBalance = IERC20(token).balanceOf(user);
        pool.closePool();
        vm.stopPrank();
        uint256 newBalance = IERC20(token).balanceOf(user);
        assertEq(newBalance, TOTAL_QUANTITY + oldBalance);
    }

    function testCannotClaimAfterClosePool() public poolCreation {
        pool.closePool();
        vm.expectRevert();
        pool.claim();
        vm.stopPrank();
    }

    function testConstructorStoresStateCorrectly() public poolCreation {
        vm.stopPrank();
        assertEq(TOTAL_QUANTITY, pool.totalQuantity());
        assertEq(AMOUNT_PER_ADDRESS, pool.amountPerAddress());
        assertEq(address(token), address(pool.token())); // type-cast errora talis erb IERC20 hamemateci
    }

    function testCreatorBalanceDecreasesOnDeployment() public poolCreation {
        vm.stopPrank();
        assertEq(usdt.balanceOf(user) + pool.BASE_FEE(), USDT_MINT);
        assertEq(token.balanceOf(user), 0);
    }

    function testClaimWhenRemainingIsLessAmountPerAddress() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(token, AMOUNT_PER_ADDRESS, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max);
        token.approve(predicted, type(uint256).max);
        pool = new AirdropPool{salt: salt}(IERC20(address(token)), AMOUNT_PER_ADDRESS, AMOUNT_PER_ADDRESS, user);
        pool.claim();
        vm.stopPrank();
        vm.prank(makeAddr("user2"));
        vm.expectRevert(IErrors.PoolEmpty.selector);
        pool.claim();
    }

    function testUserDidntApproveEnoughUSDT() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        vm.startPrank(user);
        usdt.approve(predicted, 38e6);
        token.approve(predicted, type(uint256).max);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, predicted, 38e6, 39e6));
        pool = new AirdropPool{salt: salt}(IERC20(address(token)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
    }

    function testUserDidntApproveEnoughToken() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max); // 2^256 - 1. Since 0 is uint256 so max num is 2^256-1.
        token.approve(predicted, TOTAL_QUANTITY - 1);
        vm.expectRevert(
            abi.encodeWithSelector(
                IERC20Errors.ERC20InsufficientAllowance.selector, predicted, TOTAL_QUANTITY - 1, TOTAL_QUANTITY
            )
        );
        pool = new AirdropPool{salt: salt}(IERC20(address(token)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
    }

    function testUserLackUSDTBalance() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        deal(address(usdt), user, 0); // overwrite the setUp() mint
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max);
        token.approve(predicted, type(uint256).max);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, user, 0, 39e6));
        pool = new AirdropPool{salt: salt}(IERC20(address(token)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
    }

    function testUserLackTokenBalance() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        deal(address(token), user, 0); // overwrite the setUp() mint
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max);
        token.approve(predicted, type(uint256).max);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, user, 0, TOTAL_QUANTITY));
        pool = new AirdropPool{salt: salt}(IERC20(address(token)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
    }

    // Critical

    function testClaimWhenPoolIsDrained() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode,
            abi.encode(IERC20(address(token)), AMOUNT_PER_ADDRESS, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max);
        token.approve(predicted, type(uint256).max);
        pool = new AirdropPool{salt: salt}(token, AMOUNT_PER_ADDRESS, AMOUNT_PER_ADDRESS, user);
        pool.claim();
        vm.stopPrank();
        vm.prank(makeAddr("otherUser"));
        vm.expectRevert();
        pool.claim();
        vm.stopPrank();
    }

    function testNonOwnerClosePool() public poolCreation {
        vm.stopPrank();
        vm.prank(makeAddr("attacker"));
        vm.expectRevert();
        pool.closePool();
    }

    function testZeroAddressToken() public {
        vm.prank(user);
        vm.expectRevert();
        pool = new AirdropPool(IERC20(address(0)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
    }

    function testAmountPerAddressGreaterTotal() public {
        vm.prank(user);
        vm.expectRevert();
        pool = new AirdropPool(IERC20(address(token)), 10, 1000, user);
    }

    function testZeroTotal() public {
        vm.prank(user);
        vm.expectRevert();
        pool = new AirdropPool(IERC20(address(token)), 0, AMOUNT_PER_ADDRESS, user);
    }

    function testZeroAmountPerAddress() public {
        vm.prank(user);
        vm.expectRevert();
        pool = new AirdropPool(IERC20(address(token)), TOTAL_QUANTITY, 0, user);
    }

    // Token & Fee Flow

    function testPoolEqualsTokenAmountAfterDeploy() public poolCreation {
        assertEq(token.balanceOf(address(pool)), TOTAL_QUANTITY);
        vm.stopPrank();
    }

    // Events

    function testPoolDeployedEvent() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(IERC20(address(token)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max);
        token.approve(predicted, type(uint256).max);
        vm.expectEmit(true, false, false, true);
        emit AirdropPool.PoolCreated(user, predicted, address(token), TOTAL_QUANTITY);
        pool = new AirdropPool{salt: salt}(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
        vm.stopPrank();
    }

    function testClaimedEvent() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(IERC20(address(token)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max);
        token.approve(predicted, type(uint256).max);
        pool = new AirdropPool{salt: salt}(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
        vm.expectEmit(true, false, false, true);
        emit AirdropPool.Claimed(user, AMOUNT_PER_ADDRESS);
        pool.claim();
        vm.stopPrank();
    }

    function testPoolClosedEvent() public {
        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(IERC20(address(token)), TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode), user);
        vm.startPrank(user);
        usdt.approve(predicted, type(uint256).max);
        token.approve(predicted, type(uint256).max);
        pool = new AirdropPool{salt: salt}(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, user);
        vm.expectEmit(true, false, false, true);
        emit AirdropPool.PoolClosed(token.balanceOf(address(pool)));
        pool.closePool();
        vm.stopPrank();
    }

    // Edge Cases

    function testTwoUsersClaimFromSamePool() public poolCreation {
        uint256 oldUserBalance = token.balanceOf(user);
        pool.claim();
        vm.stopPrank();
        assertEq(pool.totalQuantity(), TOTAL_QUANTITY - AMOUNT_PER_ADDRESS);

        address otherUser = makeAddr("otherUser");
        uint256 oldOtherUserBalance = token.balanceOf(otherUser);

        vm.prank(otherUser);
        pool.claim();

        assertEq(pool.totalQuantity(), TOTAL_QUANTITY - (AMOUNT_PER_ADDRESS * 2));
        assertEq(oldUserBalance + AMOUNT_PER_ADDRESS, token.balanceOf(user));
        assertEq(oldOtherUserBalance + AMOUNT_PER_ADDRESS, token.balanceOf(otherUser));
    }
}
