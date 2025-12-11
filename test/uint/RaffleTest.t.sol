//SPDX-License-Identifier:MIT
pragma solidity ^0.8.18;

import {Test} from "forge-std/Test.sol";
import {Raffle} from "../../src/Raffle.sol";
import {DeployRaffle}  from "script/DeployRaffle.s.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";
import{Vm} from "forge-std/Vm.sol";
import {VRFCoordinatorV2_5Mock} from "@chainlink/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol";
import {console} from "forge-std/console.sol";


contract RaffleTest is Test{
  Raffle public raffle ;

  HelperConfig public helperConfig ;
   
    uint256 entranceFee;
        uint256 interval;
        address vrfCoordinator;
        bytes32 gasLane;
        uint256 subscriptionId;
        uint32 callbackGasLimit;

   address public PLAYER =makeAddr("player");
   uint256 public constant STARTING_PLAYER_BALANCE = 10 ether;

     event RaffleEntered(address indexed player);
    event WinnerPicked(address indexed winner );

  function setUp () external {
    DeployRaffle deployer =new DeployRaffle();
    (raffle,helperConfig) = deployer.deployContract ();
    HelperConfig.NetworkConfig memory config =helperConfig.getConfig();
    entranceFee =config.entranceFee;
    interval =config.interval;
    vrfCoordinator =config.vrfCoordinator;
    gasLane =config.gasLane;
    subscriptionId=config.subscriptionId;
    callbackGasLimit =config.callbackGasLimit;
     
     vm.deal(PLAYER,STARTING_PLAYER_BALANCE);
  } 

function testRaflleIntIsOpenState () public view {
      assert(raffle.getRaffleState() == Raffle.RaffleState.OPEN);
}

modifier raffleEntered{
  vm.prank(PLAYER);
            raffle.enterRaffle{value: entranceFee}();
vm.warp(block.timestamp +interval +1);
vm.roll(block.number +1);
raffle.performUpkeep("");
  _;
}

function testRafflesWhenYouDontPay() public  {
 //Arrange   
vm.prank(PLAYER);
//Act //Assert
vm.expectRevert(Raffle.RAFFLE__SENDMOREETH.selector);
raffle.enterRaffle();
}
 function testgetRafflesPlayerEnter () public {
    vm.prank(PLAYER);

    raffle.enterRaffle{value: entranceFee}();

    address playeRecorded =raffle.getPlayers(0);
    assert (playeRecorded == PLAYER);
 }
function testEnteringRaffleEmitevents() public {
    vm.prank(PLAYER);
    vm.expectEmit(true,false,false,false ,address(raffle));
    emit RaffleEntered(PLAYER);
        raffle.enterRaffle{value: entranceFee}();

}
function testPlayersNotToEnterWhileRaflleCalculating() public {
    vm.prank(PLAYER);
            raffle.enterRaffle{value: entranceFee}();
vm.warp(block.timestamp +interval +1);
vm.roll(block.number +1);
raffle.performUpkeep("");

vm.expectRevert(Raffle.RAFFLE__STATENOTOPEN.selector);
vm.prank(PLAYER);
            raffle.enterRaffle{value: entranceFee}();



}

function testChechUoKeepReturnFalseIfItHasNoBalance() public {
  vm.warp(block.timestamp +interval +1);
vm.roll(block.number +1);
(bool upkeepNeeded,) = raffle.checkUpkeep("");
assert(!upkeepNeeded);
}
function testChechUoKeepReurnFalseRaffleIsNotOpen() public{
   vm.prank(PLAYER);
            raffle.enterRaffle{value: entranceFee}();
vm.warp(block.timestamp +interval +1);
vm.roll(block.number +1);
raffle.performUpkeep("");
(bool upkeepNeeded,) = raffle.checkUpkeep("");
assert(!upkeepNeeded);
}



function testPerformUpKeepIfOnlyCheckUpKeepIsTrue() public{
  vm.prank(PLAYER);
    raffle.enterRaffle{value: entranceFee}();
vm.warp(block.timestamp +interval +1);
vm.roll(block.number +1);
raffle.performUpkeep("");

}


function testPerformUpKeepRevertsIfCheckUpKeepIsFalse() public{
  uint256 currentbalance = 0;
  uint256 numPlayers = 0;
  Raffle.RaffleState rState = raffle.getRaffleState();
vm.prank(PLAYER);
raffle.enterRaffle{value: entranceFee}();
currentbalance = currentbalance+entranceFee;
numPlayers=1;
  vm.expectRevert(
    abi.encodeWithSelector(Raffle.RAFFLE__UPKEEPNOTNEEDED.selector ,currentbalance,numPlayers,rState)
  );
  raffle.performUpkeep("");

}

modifier skipFork() {
    if (block.chainid != 31337) {
        return;
    }
    _;
}

function testperformUpKeepUpdatesRaffleStateAndEmitsEvents() public skipFork{
  vm.prank(PLAYER);
  raffle.enterRaffle{value: entranceFee}();
vm.warp(block.timestamp +interval +1);
vm.roll(block.number +1);

vm.recordLogs();
raffle.performUpkeep("");

Vm.Log[] memory entries = vm.getRecordedLogs();
bytes32 requestId = entries[1].topics[1];

Raffle.RaffleState raffleState =raffle.getRaffleState();
assert(uint256(requestId) > 0 );
assert(uint256(requestId) == 1 );

}


function testfullFillrandomWordsCanOnlyExecuteAfterPerfornUpKeep(uint256 randomRequestId) public skipFork {
    // Arrange
    vm.prank(PLAYER);
    raffle.enterRaffle{value: entranceFee}();
    vm.warp(block.timestamp + interval + 1);
    vm.roll(block.number + 1);
    
    // Act - Perform upkeep and get the actual request ID
    vm.recordLogs();
    raffle.performUpkeep("");
    Vm.Log[] memory entries = vm.getRecordedLogs();
    bytes32 requestId = entries[1].topics[1];
    uint256 actualRequestId = uint256(requestId);
    
    // Skip test if the random ID happens to be the valid one
    vm.assume(randomRequestId != actualRequestId);
    
    // Assert - Should revert for any other request ID
    vm.expectRevert(VRFCoordinatorV2_5Mock.InvalidRequest.selector);
    VRFCoordinatorV2_5Mock(vrfCoordinator).fulfillRandomWords(randomRequestId, address(raffle));
}
function testfulfillRandomwordsPicksAwinnerAndResetsAndSendMoney() public skipFork {
    uint256 additionalEntrance = 3;
    uint256 startingIndex = 1;
    
    // First player enters
    vm.prank(PLAYER);
    raffle.enterRaffle{value: entranceFee}();
    
    // Additional players enter
    for (uint256 i = startingIndex; i < startingIndex + additionalEntrance; i++) {
        address newPlayer = address(uint160(i));
        hoax(newPlayer, 1 ether);
        raffle.enterRaffle{value: entranceFee}();
    }
    
    // Move time forward
    vm.warp(block.timestamp + interval + 1);
    vm.roll(block.number + 1);
    
    uint256 startingTimeStamp = raffle.getLastTimeStamp();
    uint256 prize = entranceFee * (additionalEntrance + 1);
    
    // Perform upkeep
    vm.recordLogs();
    raffle.performUpkeep("");
    Vm.Log[] memory entries = vm.getRecordedLogs();
    
    console.log("Number of log entries:", entries.length);
    
    bytes32 requestId = entries[1].topics[1];
    console.log("Request ID:", uint256(requestId));
    
    // Fulfill random words
    VRFCoordinatorV2_5Mock(vrfCoordinator).fulfillRandomWords(
        uint256(requestId),
        address(raffle)
    );
    
    // Get results
    address recentWinner = raffle.getRecentWinner();
    Raffle.RaffleState raffleState = raffle.getRaffleState();
    uint256 endingTimeStamp = raffle.getLastTimeStamp();
    
    // Debug output
    console.log("Recent Winner:", recentWinner);
    console.log("Raffle State:", uint256(raffleState));
    console.log("Starting Timestamp:", startingTimeStamp);
    console.log("Ending Timestamp:", endingTimeStamp);
    console.log("Contract Balance:", address(raffle).balance);
    console.log("Winner Balance:", recentWinner.balance);
    console.log("Prize:", prize);
    
    // Individual assertions with messages
    require(recentWinner != address(0), "Winner is zero address");
    require(uint256(raffleState) == 0, "Raffle not in OPEN state");
    require(endingTimeStamp > startingTimeStamp, "Timestamp not updated");
    require(address(raffle).balance == 0, "Contract still has balance");
}
} 
