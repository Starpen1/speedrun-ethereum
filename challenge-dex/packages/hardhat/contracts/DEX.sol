// SPDX-License-Identifier: MIT
pragma solidity 0.8.20; //Do not change the solidity version as it negatively impacts submission grading

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @title DEX
/// @notice Constant product (x * y = k) exchange between ETH and $BAL
contract DEX {
    /////////////////
    /// Errors //////
    /////////////////

    error DexAlreadyInitialized();
    error TokenTransferFailed();
    error InvalidEthAmount();
    error InvalidTokenAmount();
    error InsufficientTokenBalance(uint256 available, uint256 required);
    error InsufficientTokenAllowance(uint256 available, uint256 required);
    error EthTransferFailed(address to, uint256 amount);
    error InsufficientLiquidity(uint256 available, uint256 required);

    //////////////////////
    /// State Variables //
    //////////////////////

    uint256 private constant FEE_NUMERATOR = 997; // 0.3% fee
    uint256 private constant FEE_DENOMINATOR = 1000;

    IERC20 public immutable token;
    uint256 public totalLiquidity;
    mapping(address => uint256) public liquidity;

    ////////////////
    /// Events /////
    ////////////////

    event EthToTokenSwap(address swapper, uint256 tokenOutput, uint256 ethInput);
    event TokenToEthSwap(address swapper, uint256 tokensInput, uint256 ethOutput);
    event LiquidityProvided(address liquidityProvider, uint256 liquidityMinted, uint256 ethInput, uint256 tokensInput);
    event LiquidityRemoved(address liquidityRemover, uint256 liquidityWithdrawn, uint256 tokensOutput, uint256 ethOutput);

    ///////////////////
    /// Constructor ///
    ///////////////////

    constructor(address tokenAddr) {
        token = IERC20(tokenAddr);
    }

    ///////////////////
    /// Functions /////
    ///////////////////

    /// @notice Seeds the pool once with equal ownership given to the caller
    function init(uint256 tokens) public payable returns (uint256 initialLiquidity) {
        if (totalLiquidity != 0) revert DexAlreadyInitialized();

        initialLiquidity = address(this).balance;
        totalLiquidity = initialLiquidity;
        liquidity[msg.sender] = initialLiquidity;

        _pullTokens(tokens);
    }

    /// @notice Output amount for a swap, after the 0.3% fee
    function price(uint256 xInput, uint256 xReserves, uint256 yReserves) public pure returns (uint256 yOutput) {
        uint256 xInputWithFee = xInput * FEE_NUMERATOR;
        return (xInputWithFee * yReserves) / (xReserves * FEE_DENOMINATOR + xInputWithFee);
    }

    function getLiquidity(address lp) public view returns (uint256 lpLiquidity) {
        return liquidity[lp];
    }

    /// @notice Swaps ETH for $BAL
    function ethToToken() public payable returns (uint256 tokenOutput) {
        if (msg.value == 0) revert InvalidEthAmount();

        uint256 ethReserve = address(this).balance - msg.value;
        tokenOutput = price(msg.value, ethReserve, token.balanceOf(address(this)));

        _sendTokens(tokenOutput);
        emit EthToTokenSwap(msg.sender, tokenOutput, msg.value);
    }

    /// @notice Swaps $BAL for ETH
    function tokenToEth(uint256 tokenInput) public returns (uint256 ethOutput) {
        if (tokenInput == 0) revert InvalidTokenAmount();
        _checkFunds(tokenInput);

        ethOutput = price(tokenInput, token.balanceOf(address(this)), address(this).balance);

        _pullTokens(tokenInput);
        _sendEth(ethOutput);
        emit TokenToEthSwap(msg.sender, tokenInput, ethOutput);
    }

    /// @notice Adds ETH and $BAL at the current pool ratio
    function deposit() public payable returns (uint256 tokensDeposited) {
        if (msg.value == 0) revert InvalidEthAmount();

        uint256 ethReserve = address(this).balance - msg.value;
        // +1 wei rounds up so the pool is never under-funded
        tokensDeposited = (msg.value * token.balanceOf(address(this))) / ethReserve + 1;
        _checkFunds(tokensDeposited);

        uint256 liquidityMinted = (msg.value * totalLiquidity) / ethReserve;
        liquidity[msg.sender] += liquidityMinted;
        totalLiquidity += liquidityMinted;

        _pullTokens(tokensDeposited);
        emit LiquidityProvided(msg.sender, liquidityMinted, msg.value, tokensDeposited);
    }

    /// @notice Burns liquidity and returns the matching share of both reserves
    function withdraw(uint256 amount) public returns (uint256 ethAmount, uint256 tokenAmount) {
        uint256 available = liquidity[msg.sender];
        if (available < amount) revert InsufficientLiquidity(available, amount);

        ethAmount = (amount * address(this).balance) / totalLiquidity;
        tokenAmount = (amount * token.balanceOf(address(this))) / totalLiquidity;

        liquidity[msg.sender] = available - amount;
        totalLiquidity -= amount;

        _sendEth(ethAmount);
        _sendTokens(tokenAmount);
        emit LiquidityRemoved(msg.sender, amount, tokenAmount, ethAmount);
    }

    /////////////////////////
    /// Private Functions ///
    /////////////////////////

    function _checkFunds(uint256 required) private view {
        uint256 balance = token.balanceOf(msg.sender);
        if (balance < required) revert InsufficientTokenBalance(balance, required);

        uint256 allowance = token.allowance(msg.sender, address(this));
        if (allowance < required) revert InsufficientTokenAllowance(allowance, required);
    }

    function _pullTokens(uint256 amount) private {
        if (!token.transferFrom(msg.sender, address(this), amount)) revert TokenTransferFailed();
    }

    function _sendTokens(uint256 amount) private {
        if (!token.transfer(msg.sender, amount)) revert TokenTransferFailed();
    }

    function _sendEth(uint256 amount) private {
        (bool success, ) = msg.sender.call{ value: amount }("");
        if (!success) revert EthTransferFailed(msg.sender, amount);
    }
}
