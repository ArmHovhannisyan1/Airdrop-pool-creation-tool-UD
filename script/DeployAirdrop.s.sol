// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {Script, console2} from "forge-std/Script.sol";
import {AirdropPool} from "../src/AirdropPool.sol";
import {AirdropConfig} from "../src/AirdropConfig.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC20Mock} from "../test/mocks/MockUSDT.sol";

interface IERC20Approve {
    function approve(address spender, uint256 amount) external returns (bool);
}

contract DeployAirdrop is Script {
    uint256 constant BASE_FEE = 39e6;
    uint256 constant TOTAL_QUANTITY = 10000;
    uint256 constant AMOUNT_PER_ADDRESS = 1000;
    uint256 constant USDT_MINT = 100e6;

    uint48 constant SEPOLIA_CHAIN_ID = 11155111;

    error MissingUsdtCode(address usdt);
    error MissingTokenAddress();

    function run() external {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(privateKey);
        IERC20 usdt = IERC20(AirdropConfig.USDT_ADDRESS);
        address feeRecipient = AirdropConfig.FEE_RECIPIENT_ADDRESS;

        if (block.chainid == SEPOLIA_CHAIN_ID) {
            if (AirdropConfig.USDT_ADDRESS.code.length == 0) revert MissingUsdtCode(AirdropConfig.USDT_ADDRESS);
        } else {
            ERC20Mock mockUsdt = new ERC20Mock();
            vm.etch(AirdropConfig.USDT_ADDRESS, address(mockUsdt).code);
            ERC20Mock(AirdropConfig.USDT_ADDRESS).mint(deployer, USDT_MINT);
        }

        address tokenAddress = vm.envAddress("TOKEN_ADDRESS");
        IERC20 token;
        if (tokenAddress == address(0)) {
            if (block.chainid == SEPOLIA_CHAIN_ID) revert MissingTokenAddress();
            ERC20Mock mockToken = new ERC20Mock();
            mockToken.mint(deployer, TOTAL_QUANTITY);
            token = IERC20(address(mockToken));
        } else {
            token = IERC20(tokenAddress);
        }

        bytes32 salt = keccak256("salt1");
        bytes memory bytecode = abi.encodePacked(
            type(AirdropPool).creationCode, abi.encode(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, deployer)
        );
        address predicted = vm.computeCreate2Address(salt, keccak256(bytecode));

        console2.log("Deployer:", deployer);
        console2.log("Predicted:", predicted);
        console2.log("Fee:", BASE_FEE);
        console2.log("USDT:", address(usdt));
        console2.log("Token:", address(token));
        console2.log("FeeRecipient:", feeRecipient);

        vm.startBroadcast(privateKey);
        IERC20Approve(address(usdt)).approve(predicted, BASE_FEE);
        IERC20Approve(address(token)).approve(predicted, TOTAL_QUANTITY);
        AirdropPool pool = new AirdropPool{salt: salt}(token, TOTAL_QUANTITY, AMOUNT_PER_ADDRESS, deployer);
        vm.stopBroadcast();
        console2.log("Deployed:", address(pool));
    }
}
