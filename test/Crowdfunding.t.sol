// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Crowdfunding} from "../src/Crowdfunding.sol";

contract CrowdfundingTest is Test {
    Crowdfunding public crowdfunding;

    address private owner = address(0xA11CE);
    address private alice = address(0xB0B);
    address private bob = address(0xC0B);
    address private stranger = address(0xD0D);

    function setUp() public {
        crowdfunding = new Crowdfunding();

        vm.deal(owner, 100 ether);
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
        vm.deal(stranger, 100 ether);
    }

    function _createCampaign(uint256 goal, uint256 duration) internal returns (uint256 campaignId, uint256 deadline) {
        deadline = block.timestamp + duration;
        vm.prank(owner);
        campaignId = crowdfunding.createCampaign("Student Project", "ipfs://demo", goal, deadline);
    }

    function testCreateCampaignStoresData() public {
        (uint256 campaignId, uint256 deadline) = _createCampaign(5 ether, 7 days);

        Crowdfunding.Campaign memory campaign = crowdfunding.getCampaign(campaignId);
        assertEq(campaign.owner, owner);
        assertEq(campaign.goal, 5 ether);
        assertEq(campaign.deadline, deadline);
        assertEq(campaign.totalRaised, 0);
        assertEq(campaign.withdrawn, false);
        assertEq(campaign.title, "Student Project");
        assertEq(campaign.descriptionHash, "ipfs://demo");
    }

    function testCannotCreateCampaignWithPastDeadline() public {
        vm.prank(owner);
        vm.expectRevert(Crowdfunding.InvalidDeadline.selector);
        crowdfunding.createCampaign("Bad campaign", "ipfs://bad", 1 ether, block.timestamp);
    }

    function testCannotCreateCampaignWithZeroGoal() public {
        vm.prank(owner);
        vm.expectRevert(Crowdfunding.InvalidGoal.selector);
        crowdfunding.createCampaign("Bad campaign", "ipfs://bad", 0, block.timestamp + 1 days);
    }

    function testContribute() public {
        (uint256 campaignId,) = _createCampaign(5 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 2 ether}(campaignId);

        Crowdfunding.Campaign memory campaign = crowdfunding.getCampaign(campaignId);
        assertEq(campaign.totalRaised, 2 ether);
        assertEq(crowdfunding.getContribution(campaignId, alice), 2 ether);
    }

    function testCannotContributeZero() public {
        (uint256 campaignId,) = _createCampaign(5 ether, 7 days);

        vm.prank(alice);
        vm.expectRevert(Crowdfunding.ZeroContribution.selector);
        crowdfunding.contribute{value: 0}(campaignId);
    }

    function testTracksMultipleContributors() public {
        (uint256 campaignId,) = _createCampaign(5 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 1 ether}(campaignId);

        vm.prank(bob);
        crowdfunding.contribute{value: 3 ether}(campaignId);

        assertEq(crowdfunding.getContribution(campaignId, alice), 1 ether);
        assertEq(crowdfunding.getContribution(campaignId, bob), 3 ether);

        Crowdfunding.Campaign memory campaign = crowdfunding.getCampaign(campaignId);
        assertEq(campaign.totalRaised, 4 ether);
    }

    function testCannotWithdrawBeforeDeadline() public {
        (uint256 campaignId,) = _createCampaign(1 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 1 ether}(campaignId);

        vm.prank(owner);
        vm.expectRevert(Crowdfunding.CampaignStillActive.selector);
        crowdfunding.withdraw(campaignId);
    }

    function testCannotWithdrawIfGoalNotReached() public {
        (uint256 campaignId, uint256 deadline) = _createCampaign(5 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 1 ether}(campaignId);

        vm.warp(deadline);
        vm.prank(owner);
        vm.expectRevert(Crowdfunding.GoalNotReached.selector);
        crowdfunding.withdraw(campaignId);
    }

    function testOnlyOwnerCanWithdraw() public {
        (uint256 campaignId, uint256 deadline) = _createCampaign(2 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 1 ether}(campaignId);
        vm.prank(bob);
        crowdfunding.contribute{value: 1 ether}(campaignId);

        vm.warp(deadline);
        vm.prank(stranger);
        vm.expectRevert(Crowdfunding.NotCampaignOwner.selector);
        crowdfunding.withdraw(campaignId);
    }

    function testWithdrawWhenGoalReachedAfterDeadline() public {
        (uint256 campaignId, uint256 deadline) = _createCampaign(2 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 1 ether}(campaignId);
        vm.prank(bob);
        crowdfunding.contribute{value: 1 ether}(campaignId);

        uint256 ownerBefore = owner.balance;

        vm.warp(deadline);
        vm.prank(owner);
        crowdfunding.withdraw(campaignId);

        assertEq(owner.balance, ownerBefore + 2 ether);

        Crowdfunding.Campaign memory campaign = crowdfunding.getCampaign(campaignId);
        assertEq(campaign.withdrawn, true);
    }

    function testRefundWhenGoalNotReachedAfterDeadline() public {
        (uint256 campaignId, uint256 deadline) = _createCampaign(5 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 2 ether}(campaignId);

        uint256 aliceBefore = alice.balance;

        vm.warp(deadline);
        vm.prank(alice);
        crowdfunding.refund(campaignId);

        assertEq(alice.balance, aliceBefore + 2 ether);
        assertEq(crowdfunding.getContribution(campaignId, alice), 0);
    }

    function testCannotRefundTwice() public {
        (uint256 campaignId, uint256 deadline) = _createCampaign(5 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 1 ether}(campaignId);

        vm.warp(deadline);
        vm.prank(alice);
        crowdfunding.refund(campaignId);

        vm.prank(alice);
        vm.expectRevert(Crowdfunding.NothingToRefund.selector);
        crowdfunding.refund(campaignId);
    }

    function testCannotRefundWhenGoalReached() public {
        (uint256 campaignId, uint256 deadline) = _createCampaign(1 ether, 7 days);

        vm.prank(alice);
        crowdfunding.contribute{value: 1 ether}(campaignId);

        vm.warp(deadline);
        vm.prank(alice);
        vm.expectRevert(Crowdfunding.GoalWasReached.selector);
        crowdfunding.refund(campaignId);
    }
}
