# FreelanceChain - Decentralized Freelancer Reputation & Escrow Platform Contract

A decentralized freelancer reputation and escrow platform built on the Stacks blockchain. FreelanceChain enables trustless work agreements between clients and freelancers with built-in escrow protection, reputation tracking, and community-driven dispute resolution through peer jury voting.

## Overview

FreelanceChain solves trust issues in freelance work by providing a transparent, blockchain-based platform where payments are held in escrow until project completion, and disputes are resolved through community jury voting rather than centralized arbitration.

## Key Features

### Escrow System
Work agreements automatically lock client payments in a smart contract escrow. Funds are only released when the client marks the project as complete, ensuring freelancers receive payment for completed work.

### Reputation System
Both clients and freelancers build on-chain reputation through completed projects, dispute outcomes, and peer reviews. Reputation points start at 100 and adjust based on platform activity.

### Community Dispute Resolution
When conflicts arise, community members can stake STX tokens to join a jury panel. Five-member juries vote on dispute outcomes, with the majority decision determining fund distribution.

### Transparent Reviews
After project completion, both parties can submit ratings and written feedback, creating a public record of work quality and client behavior.

## Smart Contract Architecture

### Data Structures

**Freelancer Registry**
- Reputation points
- Projects completed
- Lifetime earnings
- Dispute outcomes (favorable/unfavorable)
- Account status

**Client Registry**
- Contracts initiated
- Cumulative spending
- Reputation points
- Account status

**Project Agreements**
- Hiring client and assigned freelancer
- Escrowed payment amount
- Work description
- Agreement state (pending, active, completed, disputed)
- Timestamps for creation, completion, and disputes

**Project Feedback**
- Client and freelancer satisfaction scores (1-5 stars)
- Written feedback from both parties
- Feedback timestamp

**Dispute Cases**
- Disputed project ID
- Dispute initiator and justification
- Case status (open, voting, resolved)
- Jury panel (up to 5 members)
- Vote tallies
- Winning party

### Configuration Parameters

- **Minimum Juror Stake**: 1,000,000 microSTX (1 STX)
- **Dispute Voting Window**: 1,008 blocks (approximately 7 days)
- **Jury Compensation Rate**: 10% of disputed amount distributed to jurors

## Core Functions

### Account Registration

**register-as-freelancer**
Creates a new freelancer profile with initial reputation of 100 points. Users can only register once.

**register-as-client**
Creates a new client profile with initial reputation of 100 points. Users can only register once.

### Project Management

**establish-work-agreement**
Client creates a new work agreement by specifying the freelancer, payment amount, and project description. Payment is immediately transferred to contract escrow.

Parameters:
- selected-freelancer: principal address of freelancer
- payment-amount: amount in microSTX
- project-details: work description (max 500 characters)

Returns: unique project identifier

**accept-work-agreement**
Freelancer accepts a pending project, changing its state to active.

Parameters:
- project-id: unique project identifier

**finalize-project-and-release-payment**
Client marks project as complete, releasing escrowed funds to freelancer. Updates reputation and statistics for both parties.

Parameters:
- project-id: unique project identifier

**submit-project-review**
Either party can submit a rating (1-5 stars) and written feedback after project completion.

Parameters:
- project-id: unique project identifier
- star-rating: satisfaction score (1-5)
- written-review: feedback text (max 500 characters)

### Dispute Resolution

**open-dispute-case**
Either client or freelancer can open a dispute for an active project, changing its state to disputed.

Parameters:
- project-id: unique project identifier
- dispute-reasoning: justification for dispute (max 500 characters)

Returns: unique dispute case identifier

**stake-and-join-jury**
Community members stake the minimum required STX to join a dispute jury panel. Once five jurors join, the case transitions to voting status.

Parameters:
- case-id: unique dispute identifier

**cast-jury-vote**
Jurors cast their vote on the dispute outcome within the voting window. True supports the client, false supports the freelancer.

Parameters:
- case-id: unique dispute identifier
- vote-supports-client: boolean vote direction

### Read-Only Functions

**fetch-freelancer-profile**
Retrieves complete freelancer profile information.

**fetch-client-profile**
Retrieves complete client profile information.

**fetch-project-agreement**
Retrieves work agreement details.

**fetch-project-feedback**
Retrieves performance reviews for a project.

**fetch-dispute-details**
Retrieves dispute case information including voting status.

**get-current-project-counter**
Returns the next available project identifier.

**get-current-dispute-counter**
Returns the next available dispute case identifier.

## Error Codes

- **u100**: ERR-UNAUTHORIZED-ACCESS - User lacks permission for this action
- **u101**: ERR-RESOURCE-NOT-FOUND - Requested resource does not exist
- **u102**: ERR-INVALID-PAYMENT-AMOUNT - Payment amount or parameter invalid
- **u103**: ERR-PROFILE-ALREADY-REGISTERED - User already has an account
- **u104**: ERR-INVALID-CONTRACT-STATE - Action not allowed in current state
- **u105**: ERR-INSUFFICIENT-JURY-STAKE - Stake amount below minimum requirement
- **u106**: ERR-DISPUTE-VOTING-EXPIRED - Voting period has ended

## Usage Workflow

### Standard Project Flow

1. Client registers using register-as-client
2. Freelancer registers using register-as-freelancer
3. Client creates work agreement with establish-work-agreement
4. Freelancer accepts agreement with accept-work-agreement
5. Freelancer completes work
6. Client releases payment with finalize-project-and-release-payment
7. Both parties submit reviews with submit-project-review

### Dispute Resolution Flow

1. Either party opens dispute with open-dispute-case
2. Five community members join jury with stake-and-join-jury
3. Each juror votes with cast-jury-vote within the voting window
4. Majority vote determines which party receives escrowed funds
5. Jurors receive compensation from the 10% jury fee

## Technical Requirements

- Clarity smart contract language
- Stacks blockchain
- STX token for payments and staking

## Security Considerations

- Payments are held in contract escrow until proper authorization
- Only authorized parties can perform state-changing operations
- Juror votes are permanent and cannot be changed
- Dispute voting has time limits to ensure resolution
- All state changes are validated before execution