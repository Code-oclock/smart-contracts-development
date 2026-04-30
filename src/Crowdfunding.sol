// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract Crowdfunding {
    error EmptyTitle();
    error InvalidGoal();
    error InvalidDeadline();
    error CampaignNotFound();
    error CampaignFinished();
    error ZeroContribution();
    error NotCampaignOwner();
    error CampaignStillActive();
    error GoalNotReached();
    error AlreadyWithdrawn();
    error GoalWasReached();
    error NothingToRefund();
    error TransferFailed();
    error ReentrancyGuard();

    struct Campaign {
        address owner;
        string title;
        string descriptionHash;
        uint256 goal;
        uint256 deadline;
        uint256 totalRaised;
        bool withdrawn;
    }

    uint256 public campaignCount;
    uint256 private locked = 1;

    mapping(uint256 => Campaign) private campaigns;
    mapping(uint256 => mapping(address => uint256)) private contributions;

    event CampaignCreated(
        uint256 indexed campaignId,
        address indexed owner,
        string title,
        uint256 goal,
        uint256 deadline
    );
    event ContributionReceived(
        uint256 indexed campaignId,
        address indexed contributor,
        uint256 amount,
        uint256 totalRaised
    );
    event FundsWithdrawn(
        uint256 indexed campaignId,
        address indexed owner,
        uint256 amount
    );
    event RefundIssued(
        uint256 indexed campaignId,
        address indexed contributor,
        uint256 amount
    );

    modifier onlyExistingCampaign(uint256 campaignId) {
        if (campaignId >= campaignCount) revert CampaignNotFound();
        _;
    }

    modifier nonReentrant() {
        if (locked != 1) revert ReentrancyGuard();
        locked = 2;
        _;
        locked = 1;
    }

    function createCampaign(
        string calldata title,
        string calldata descriptionHash,
        uint256 goal,
        uint256 deadline
    ) external returns (uint256 campaignId) {
        if (bytes(title).length == 0) revert EmptyTitle();
        if (goal == 0) revert InvalidGoal();
        if (deadline <= block.timestamp) revert InvalidDeadline();

        campaignId = campaignCount;
        campaigns[campaignId] = Campaign({
            owner: msg.sender,
            title: title,
            descriptionHash: descriptionHash,
            goal: goal,
            deadline: deadline,
            totalRaised: 0,
            withdrawn: false
        });

        campaignCount = campaignCount + 1;

        emit CampaignCreated(campaignId, msg.sender, title, goal, deadline);
    }

    function contribute(
        uint256 campaignId
    ) external payable onlyExistingCampaign(campaignId) {
        Campaign storage campaign = campaigns[campaignId];
        if (block.timestamp >= campaign.deadline) revert CampaignFinished();
        if (msg.value == 0) revert ZeroContribution();

        campaign.totalRaised = campaign.totalRaised + msg.value;
        contributions[campaignId][msg.sender] =
            contributions[campaignId][msg.sender] +
            msg.value;

        emit ContributionReceived(
            campaignId,
            msg.sender,
            msg.value,
            campaign.totalRaised
        );
    }

    function withdraw(
        uint256 campaignId
    ) external nonReentrant onlyExistingCampaign(campaignId) {
        Campaign storage campaign = campaigns[campaignId];
        if (msg.sender != campaign.owner) revert NotCampaignOwner();
        if (block.timestamp < campaign.deadline) revert CampaignStillActive();
        if (campaign.totalRaised < campaign.goal) revert GoalNotReached();
        if (campaign.withdrawn) revert AlreadyWithdrawn();

        campaign.withdrawn = true;
        uint256 amount = campaign.totalRaised;

        (bool success, ) = campaign.owner.call{value: amount}("");
        if (!success) revert TransferFailed();

        emit FundsWithdrawn(campaignId, campaign.owner, amount);
    }

    function refund(
        uint256 campaignId
    ) external nonReentrant onlyExistingCampaign(campaignId) {
        Campaign storage campaign = campaigns[campaignId];
        if (block.timestamp < campaign.deadline) revert CampaignStillActive();
        if (campaign.totalRaised >= campaign.goal) revert GoalWasReached();

        uint256 amount = contributions[campaignId][msg.sender];
        if (amount == 0) revert NothingToRefund();

        contributions[campaignId][msg.sender] = 0;

        (bool success, ) = msg.sender.call{value: amount}("");
        if (!success) revert TransferFailed();

        emit RefundIssued(campaignId, msg.sender, amount);
    }

    function getCampaign(
        uint256 campaignId
    ) external view onlyExistingCampaign(campaignId) returns (Campaign memory) {
        return campaigns[campaignId];
    }

    function getContribution(
        uint256 campaignId,
        address contributor
    ) external view onlyExistingCampaign(campaignId) returns (uint256) {
        return contributions[campaignId][contributor];
    }

    function isGoalReached(
        uint256 campaignId
    ) external view onlyExistingCampaign(campaignId) returns (bool) {
        Campaign storage campaign = campaigns[campaignId];
        return campaign.totalRaised >= campaign.goal;
    }
}
