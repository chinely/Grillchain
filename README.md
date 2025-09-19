# Food Truck Franchise Network

A Stacks blockchain smart contract for managing food truck franchises with automated revenue sharing and partnership management.

## Overview

This smart contract enables food truck operators to:
- Register their trucks as franchises
- Add business partners with revenue sharing agreements
- Process daily sales with automatic distribution
- Manage licensing and operational status
- Track and withdraw accumulated revenue shares

## Features

### Core Functionality
- **Truck Registration**: Register new food trucks with customizable franchise cuts (up to 35%)
- **Partner Management**: Add business partners with specific revenue sharing percentages
- **Revenue Distribution**: Automatic distribution of daily sales among partners based on their shares
- **License Management**: Toggle operational licensing status
- **Secure Operations**: Built-in permission controls and validation

### Revenue Model
- Franchise owner (head chef) sets a franchise cut percentage (max 35%)
- Remaining revenue is distributed among partners based on their agreed shares
- Partners can withdraw accumulated revenue at any time

## Contract Structure

### Data Maps
- `food-trucks`: Store truck information and operational status
- `partners`: Track partner relationships and revenue shares
- `revenue-shares`: Accumulate pending revenue for each partner
- `truck-partners`: Maintain lists of partners for each truck

### Key Constants
- `MAX-FRANCHISE-CUT`: Maximum franchise percentage (35%)
- `REVENUE-BASIS`: Base unit for percentage calculations (1000 = 100%)

## Public Functions

### Core Operations

#### `register-truck`
```clarity
(register-truck truck-name daily-operating-fee franchise-cut)
```
Register a new food truck franchise.
- **Parameters**:
  - `truck-name`: Name of the food truck (max 128 characters)
  - `daily-operating-fee`: Daily fee required to start operations (µSTX)
  - `franchise-cut`: Percentage cut for franchise owner (0-350, where 350 = 35%)
- **Returns**: Truck ID on success
- **Permissions**: Anyone can register

#### `add-partner`
```clarity
(add-partner truck-id partner revenue-share role)
```
Add a business partner to an existing truck.
- **Parameters**:
  - `truck-id`: Target truck ID
  - `partner`: Principal address of new partner
  - `revenue-share`: Share of revenue (deducted from head chef's share)
  - `role`: Partner's role description (max 32 characters)
- **Returns**: Boolean success
- **Permissions**: Head chef only, truck must not be operating

#### `start-operations`
```clarity
(start-operations truck-id)
```
Begin daily operations by paying the operating fee.
- **Parameters**:
  - `truck-id`: Truck to start operations for
- **Returns**: Boolean success
- **Requirements**: Truck must be licensed, not already operating, sender must have sufficient STX

#### `process-daily-sales`
```clarity
(process-daily-sales truck-id cashier sales-revenue)
```
Process end-of-day sales and distribute revenue.
- **Parameters**:
  - `truck-id`: Operating truck ID
  - `cashier`: Principal handling the transaction
  - `sales-revenue`: Total daily sales in µSTX
- **Returns**: Boolean success
- **Requirements**: Truck must be licensed and operating

#### `withdraw-revenue`
```clarity
(withdraw-revenue truck-id)
```
Withdraw accumulated revenue shares.
- **Parameters**:
  - `truck-id`: Truck ID to withdraw from
- **Returns**: Amount withdrawn
- **Permissions**: Partners with pending revenue only

#### `toggle-license-status`
```clarity
(toggle-license-status truck-id)
```
Enable or disable truck's operational license.
- **Parameters**:
  - `truck-id`: Target truck ID
- **Returns**: Boolean success
- **Permissions**: Head chef only

## Read-Only Functions

### Information Queries

#### `get-truck`
```clarity
(get-truck truck-id)
```
Retrieve complete truck information.

#### `get-partner`
```clarity
(get-partner truck-id partner)
```
Get partner details for a specific truck.

#### `get-revenue-share`
```clarity
(get-revenue-share truck-id partner)
```
Check pending revenue for a partner.

#### `get-truck-partners`
```clarity
(get-truck-partners truck-id)
```
List all partners for a truck.

#### `get-next-truck-id`
```clarity
(get-next-truck-id)
```
Get the next available truck ID.

#### `truck-exists`
```clarity
(truck-exists truck-id)
```
Check if a truck ID exists.

#### `get-total-trucks`
```clarity
(get-total-trucks)
```
Get total number of registered trucks.

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| 100 | ERR-NOT-PERMITTED | Action not permitted for caller |
| 101 | ERR-TRUCK-NOT-FOUND | Truck ID does not exist |
| 102 | ERR-INVALID-INPUT | Invalid parameter provided |
| 103 | ERR-ALREADY-OPERATING | Truck is already operating |
| 104 | ERR-INSUFFICIENT-PAYMENT | Insufficient STX balance |
| 105 | ERR-NO-REVENUE-SHARE | No revenue available to withdraw |

## Usage Examples

### 1. Register a New Truck
```clarity
(contract-call? .food-truck-franchise register-truck 
    "Tasty Tacos" 
    u1000000    ;; 1 STX daily fee
    u200)       ;; 20% franchise cut
```

### 2. Add a Business Partner
```clarity
(contract-call? .food-truck-franchise add-partner 
    u1          ;; truck-id
    'SP123...   ;; partner address
    u300        ;; 30% revenue share
    "supplier")
```

### 3. Start Operations
```clarity
(contract-call? .food-truck-franchise start-operations u1)
```

### 4. Process Daily Sales
```clarity
(contract-call? .food-truck-franchise process-daily-sales 
    u1          ;; truck-id
    'SP456...   ;; cashier
    u5000000)   ;; 5 STX in sales
```

### 5. Withdraw Revenue
```clarity
(contract-call? .food-truck-franchise withdraw-revenue u1)
```

## Security Considerations

- **Permission Control**: Only head chefs can add partners and toggle licenses
- **Input Validation**: All functions validate parameters and state requirements
- **Balance Checks**: Ensures sufficient STX before transfers
- **State Management**: Prevents operations on inactive or unlicensed trucks

## Deployment Requirements

- Stacks blockchain network
- Clarity smart contract support
- STX tokens for operations

