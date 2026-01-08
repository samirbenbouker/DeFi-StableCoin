// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {DecentralizedStableCoin} from "./DecentralizedStableCoin.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/interfaces/IERC20.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";
import {OracleLib} from "src/libraries/OracleLib.sol";

/**
 * @title DSCEngine
 * @author Samir Ben Bouker
 *
 * The system is designed to be as minimal as possible, and have the tokens maintain a 1 token == 1$ peg
 * This stablecoin has the properites:
 *  - Exogenous Collateral
 *  - Dollar Pegged
 *  - Algoritmically Stable
 *
 * It is similar to DAI if DAI had no governance, no fees, and was only backed by WETH and WBTC.
 *
 * Our DSC system should always be "overcollateralized". At no point, should the value of all collateral <= the $ backd value of all the DSC
 *
 * @notice this contract is the core of the DSC System. It handles all the logic for mining and redeeming DSC, as well as depositing & withdrawing collateral
 * @notice this contract is VERY loosely based on the MakerDAO DSS (DAI) system
 */
contract DSCEngine is ReentrancyGuard {
    /**
     * ERRORS
     */
    error DSCEngine__NeedsMoreThanZero();
    error DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeSameLength();
    error DSCEngine__NotAllowedToken();
    error DSCEngine__TransferFailed();
    error DSCEngine__BreaksHealthFactor(uint256 userHealthFactor);
    error DSCEngine__MintFailed();
    error DSCEngine__HealthFactorOk();
    error DSCEngine__HealthFactorNotImproved();

    using OracleLib for AggregatorV3Interface;

    /**
     * STATE VARIABLES
     */
    uint256 private constant ADDITIONAL_FEED_PRECISION = 1e10;
    uint256 private constant PRECISION = 1e18;
    uint256 private constant LIQUIDATION_THRESHOLD = 50; // 200% overcollateralized
    uint256 private constant LIQUIDATION_PRECISION = 100;
    uint256 private constant LIQUIDATION_BONUS = 10; // 10%
    uint256 private constant MIN_HEALTH_FACTOR = 1e18;

    mapping(address token => address priceFeed) private sPriceFeeds;
    mapping(address user => mapping(address token => uint256 amount)) private sCollateralDeposited;
    mapping(address user => uint256 amountDscMinted) private sDscMinted;

    address[] private sCollateralTokens;

    DecentralizedStableCoin private immutable I_DSC;

    /**
     * EVENTS
     */
    event CollateralDeposited(address indexed user, address indexed token, uint256 indexed amount);
    event CollateralRedeemed(
        address indexed redeemedFrom, address indexed redeemedTo, address indexed token, uint256 amount
    );

    /**
     * MODIFIERS
     */
    modifier moreThanZero(uint256 _amount) {
        _moreThanZero(_amount);
        _;
    }

    modifier isAllowedToken(address _token) {
        _isAllowedToken(_token);
        _;
    }

    /**
     * FUNCTIONS
     */
    constructor(address[] memory _tokenAddreses, address[] memory _priceFeedAddresses, address _dscAddress) {
        if (_tokenAddreses.length != _priceFeedAddresses.length) {
            revert DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeSameLength();
        }

        for (uint256 i = 0; i < _tokenAddreses.length; i++) {
            sPriceFeeds[_tokenAddreses[i]] = _priceFeedAddresses[i];
            sCollateralTokens.push(_tokenAddreses[i]);
        }

        I_DSC = DecentralizedStableCoin(_dscAddress);
    }

    /**
     * EXTERNAL FUNCTIONS
     */

    /**
     *
     * @param _tokenCollateralAddress the address of the token to deposit as collateral
     * @param _amountCollateral the amount of collateral to deposit
     * @param _amountDscToMint the amount of decentralized stablecoin to min
     * @notice this function will deposit your collateral and mint DSC in one transaction
     */
    function depositCollateralAndMintDsc(
        address _tokenCollateralAddress,
        uint256 _amountCollateral,
        uint256 _amountDscToMint
    ) external {
        depositCollateral(_tokenCollateralAddress, _amountCollateral);
        mintDsc(_amountDscToMint);
    }

    /**
     * @param _tokenCollateralAddress the collateral address to redeem
     * @param _amountCollateral the amount of collateral to redeem
     * @param _amountDscToBurn the amount of dsc to burn
     * @notice this function burns DSC and redeems underlying collateral in one transaction
     */
    function redeemCollateralForDsc(
        address _tokenCollateralAddress,
        uint256 _amountCollateral,
        uint256 _amountDscToBurn
    ) external {
        burnDsc(_amountDscToBurn);
        redeemCollateral(_tokenCollateralAddress, _amountCollateral);
        // redeem collateral already checks health factor
    }

    /**
     * If we do start nearning undercollateralization, we need someone to liquidate positions
     *
     * 100$ ETH backing 50$ DSC
     * 20$ ETH back 50$ DSC <- DSC isn't worth 1$!!!
     *
     * 75$ backing 50$ DSC
     * Liquidator take $75 backing and burns off the 50$ DSC
     *
     * If someone is almost undercollateralized, we will pay you to liquidate them!
     */

    /**
     *
     * @param _collateral the erc20 collateral address to liquidate from the user
     * @param _user the user who has broken the health factor. their _healthFactor should be below MIN_HEALTH_FACTOR
     * @param _debtToCover the amount of DSC you want to burn to improve the users health factor
     * @notice you can partially liquidate a user
     * @notice you will get a liquidation bonus for takin the users funds
     * @notice this function working assumes the protocol will be roughly 200% overcollateralized in order for this to work
     * @notice a known bug would be if the protocol were 100% or less collateralized, then we wouldn't be able to incentive the liquidators
     * for exmaple, if the price of the collateral plummeted before anyone could be liquidated
     */
    function liquidate(address _collateral, address _user, uint256 _debtToCover)
        external
        moreThanZero(_debtToCover)
        nonReentrant
    {
        // need to check health factor of the user
        uint256 startingUserHealthFactor = _healthFactor(_user);
        if (startingUserHealthFactor >= MIN_HEALTH_FACTOR) {
            revert DSCEngine__HealthFactorOk();
        }

        /**
         * We want to burn their DSC "debt" and take their collateral
         * Bad User: 140$ ETH, 100$ DSC
         * debtToCover = 100$
         * 100$ of DSC == ??? ETH
         * 0.05 ETH
         */
        uint256 tokenAmountFromDebtCovered = getTokenAmountFromUsd(_collateral, _debtToCover);
        /**
         * And give them a 10% bonus, so we are giving the liquidator 110$ of WETH for 100 DSC
         * We shuld implement a feature to liquidate in the event the protocol is insolvent and sweep extra amounts into a treasury
         * 0.05 * 0.1 = 0.005. Getting 0.055
         */
        uint256 bonusCollateral = (tokenAmountFromDebtCovered * LIQUIDATION_BONUS) / LIQUIDATION_PRECISION;
        uint256 totalCollateralToRedeem = tokenAmountFromDebtCovered + bonusCollateral;

        _redeemCollateral(_collateral, totalCollateralToRedeem, _user, msg.sender);
        _burnDsc(_debtToCover, _user, msg.sender);

        uint256 endingUserHealthFactor = _healthFactor(_user);
        if (endingUserHealthFactor <= startingUserHealthFactor) {
            revert DSCEngine__HealthFactorNotImproved();
        }

        _revertIfHealthFactorIsBroken(msg.sender);
    }

    function getHealthFactor() external view {}

    /**
     * INTERNAL FUNCTIONS
     */
    function _moreThanZero(uint256 _amount) internal pure {
        if (_amount == 0) {
            revert DSCEngine__NeedsMoreThanZero();
        }
    }

    function _isAllowedToken(address _token) internal view {
        if (sPriceFeeds[_token] == address(0)) {
            revert DSCEngine__NotAllowedToken();
        }
    }

    function _getAccountInformation(address _user)
        private
        view
        returns (uint256 totalDscMinted, uint256 collateralValueInUsd)
    {
        totalDscMinted = sDscMinted[_user];
        collateralValueInUsd = getAccountCollateralValue(_user);
    }

    function _redeemCollateral(address _tokenCollateralAddress, uint256 _amountCollateral, address _from, address _to)
        private
    {
        sCollateralDeposited[_from][_tokenCollateralAddress] -= _amountCollateral;
        emit CollateralRedeemed(_from, _to, _tokenCollateralAddress, _amountCollateral);

        bool success = IERC20(_tokenCollateralAddress).transfer(_to, _amountCollateral);
        if (!success) {
            revert DSCEngine__TransferFailed();
        }
    }

    /**
     * @dev low-level internal function, do now call unless the function calling it is checking for health factors being broken
     */
    function _burnDsc(uint256 _amountDscToBurn, address _onBehalfOf, address _dscFrom) private {
        sDscMinted[_onBehalfOf] -= _amountDscToBurn;

        bool success = I_DSC.transferFrom(_dscFrom, address(this), _amountDscToBurn);
        //this conditional is hypothtically unreachable
        if (!success) {
            revert DSCEngine__TransferFailed();
        }

        I_DSC.burn(_amountDscToBurn);
    }

    /**
     * Returns hwo close to liquidation a user is
     * If a user goes below 1, then they can get liquidated
     */
    function _healthFactor(address _user) private view returns (uint256) {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = _getAccountInformation(_user);
        return _calculateHealthFactor(totalDscMinted, collateralValueInUsd);
    }

    function _calculateHealthFactor(uint256 _totalDscMinted, uint256 _collateralValueInUsd)
        internal
        pure
        returns (uint256)
    {
        if (_totalDscMinted == 0) return type(uint256).max;
        uint256 collateralAdjustedForThreshold = (_collateralValueInUsd * LIQUIDATION_THRESHOLD) / LIQUIDATION_PRECISION;
        // example:
        // 150$ ETH / 100 DSC = 1.5
        // 150 * 50 = 7500 / 100 = (75 / 100) < 1

        // 1000$ ETH / 100 DSC
        // 1000 * 50 = 50000 / 100 = (500 / 100) > 1
        return (collateralAdjustedForThreshold * PRECISION / _totalDscMinted);
    }

    // 1. check health factor (do they have enough collateral?)
    // 2. revert if the don't
    function _revertIfHealthFactorIsBroken(address _user) internal view {
        uint256 userHealthFactor = _healthFactor(_user);
        if (userHealthFactor < MIN_HEALTH_FACTOR) {
            revert DSCEngine__BreaksHealthFactor(userHealthFactor);
        }
    }

    /**
     * PUBLIC FUNCTIONS
     */

    function calculateHealthFactor(uint256 totalDscMinted, uint256 collateralValueInUsd)
        external
        pure
        returns (uint256)
    {
        return _calculateHealthFactor(totalDscMinted, collateralValueInUsd);
    }

    /**
     * @notice follows CEI
     * @param _tokenCollateralAddress the address of the token to deposit as collateral
     * @param _amountCollateral the amount of collateral to deposit
     */
    function depositCollateral(address _tokenCollateralAddress, uint256 _amountCollateral)
        public
        moreThanZero(_amountCollateral)
        isAllowedToken(_tokenCollateralAddress)
        nonReentrant
    {
        sCollateralDeposited[msg.sender][_tokenCollateralAddress] += _amountCollateral;
        emit CollateralDeposited(msg.sender, _tokenCollateralAddress, _amountCollateral);

        bool success = IERC20(_tokenCollateralAddress).transferFrom(msg.sender, address(this), _amountCollateral);
        if (!success) {
            revert DSCEngine__TransferFailed();
        }
    }

    /**
     * @notice follows CEI
     * @param _amountDscToMint the amount of decentralized stablecoin to mint
     * @notice they must hae more collateral value than the minimum threshold
     */
    function mintDsc(uint256 _amountDscToMint) public moreThanZero(_amountDscToMint) nonReentrant {
        sDscMinted[msg.sender] += _amountDscToMint;
        _revertIfHealthFactorIsBroken(msg.sender);
        bool minted = I_DSC.mint(msg.sender, _amountDscToMint);
        if (!minted) {
            revert DSCEngine__MintFailed();
        }
    }

    // in order to redeem collateral:
    // 1. health factor must be over 1 AFTER collateral pullder
    function redeemCollateral(address _tokenCollateralAddress, uint256 _amountCollateral)
        public
        moreThanZero(_amountCollateral)
        nonReentrant
    {
        _redeemCollateral(_tokenCollateralAddress, _amountCollateral, msg.sender, msg.sender);
        _revertIfHealthFactorIsBroken(msg.sender);
    }

    function burnDsc(uint256 _amount) public moreThanZero(_amount) {
        _burnDsc(_amount, msg.sender, msg.sender);
        _revertIfHealthFactorIsBroken(msg.sender); // i don't think this would ever hit...
    }

    /**
     * Public view functions
     */
    function getAccountCollateralValue(address _user) public view returns (uint256 totalCollateralValueInUsd) {
        for (uint256 i = 0; i < sCollateralTokens.length; i++) {
            address token = sCollateralTokens[i];
            uint256 amount = sCollateralDeposited[_user][token];
            totalCollateralValueInUsd += getUsdValue(token, amount);
        }

        return totalCollateralValueInUsd;
    }

    function getUsdValue(address _token, uint256 _amount) public view returns (uint256) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(sPriceFeeds[_token]);
        (, int256 price,,,) = priceFeed.stalePriceCheckLatestRoundData();
        // forge-lint: disable-next-line(unsafe-typecast)
        return ((uint256(price) * ADDITIONAL_FEED_PRECISION) * _amount) / PRECISION;
    }

    function getTokenAmountFromUsd(address _token, uint256 _usdAmountInWei) public view returns (uint256) {
        /**
         * price of ETH (token)
         * $/Eth ETH ???
         * 2000$ / ETH, 1000$ = 0.5 ETH
         */
        AggregatorV3Interface priceFeed = AggregatorV3Interface(sPriceFeeds[_token]);
        (, int256 price,,,) = priceFeed.stalePriceCheckLatestRoundData();
        // forge-lint: disable-next-line(unsafe-typecast)
        return (_usdAmountInWei * PRECISION) / (uint256(price) * ADDITIONAL_FEED_PRECISION);
    }

    function getAccountInformation(address _user)
        external
        view
        returns (uint256 totalDscMinted, uint256 collateralValueInUsd)
    {
        (totalDscMinted, collateralValueInUsd) = _getAccountInformation(_user);
    }

    function getCollateralBalanceOfUser(address _user, address _token) external view returns (uint256) {
        return sCollateralDeposited[_user][_token];
    }

    function getPrecision() external pure returns (uint256) {
        return PRECISION;
    }

    function getAdditionalFeedPrecision() external pure returns (uint256) {
        return ADDITIONAL_FEED_PRECISION;
    }

    function getLiquidationThreshold() external pure returns (uint256) {
        return LIQUIDATION_THRESHOLD;
    }

    function getLiquidationBonus() external pure returns (uint256) {
        return LIQUIDATION_BONUS;
    }

    function getLiquidationPrecision() external pure returns (uint256) {
        return LIQUIDATION_PRECISION;
    }

    function getMinHealthFactor() external pure returns (uint256) {
        return MIN_HEALTH_FACTOR;
    }

    function getCollateralTokens() external view returns (address[] memory) {
        return sCollateralTokens;
    }

    function getDsc() external view returns (address) {
        return address(I_DSC);
    }

    function getCollateralTokenPriceFeed(address _token) external view returns (address) {
        return sPriceFeeds[_token];
    }

    function getHealthFactor(address _user) external view returns (uint256) {
        return _healthFactor(_user);
    }
}
