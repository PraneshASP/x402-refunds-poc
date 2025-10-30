# Product Requirements Document: X402 自动退款系统

## 1. 产品概述

### 1.1 项目名称
X402 Autonomous Refund Mechanism (x402-refunds-poc)

### 1.2 产品定位
一个基于多链区块链的自动退款系统，为 x402 支付协议提供去中心化的退款保障机制，通过智能合约/链上程序托管保证金和密码学签名授权，实现无需人工干预的即时退款。支持 EVM 兼容链（Base、Ethereum 等）和 Solana 生态。

### 1.3 核心价值
- **客户保护**：预付费后服务失败时，客户可自主追回资金
- **即时退款**：无需等待人工审核，链上自动执行
- **去信任化**：通过智能合约保证金机制，降低信任成本
- **透明可追溯**：所有退款操作记录在链上
- **多链兼容**：同时支持 EVM 和 Solana，覆盖更广泛的用户群体

---

## 2. 问题陈述

### 2.1 业务场景
在 x402 支付协议中：
- 客户需要预先支付 API 请求费用
- 服务器收款后可能无法交付服务（故障、恶意行为等）
- 传统退款依赖人工处理，效率低且需要信任中介

### 2.2 核心痛点
1. **信任风险**：客户担心预付款后无法获得服务或退款
2. **效率低下**：人工争议解决流程耗时长
3. **资金锁定**：失败交易资金被占用，影响现金流

---

## 3. 目标用户

### 3.1 主要用户
- **API 客户端开发者**：需要调用付费 API 服务的开发者
- **API 服务提供商**：提供 x402 付费 API 的服务商
- **支付促进者**：提供 x402 支付结算的中间服务

### 3.2 使用场景
- 微服务之间的付费调用
- AI API 调用（如 GPT、Claude API）
- 数据服务订阅
- 区块链 RPC 调用

---

## 4. 核心功能需求

### 4.1 功能模块

#### 4.1.1 智能合约托管系统
**功能**：`BondedEscrow.sol`

| 功能点 | 优先级 | 描述 |
|--------|--------|------|
| 保证金存入 | P0 | 服务商存入 USDC 作为保证金 |
| 最小保证金验证 | P0 | 确保保证金不低于最低要求 |
| 退款声明处理 | P0 | 验证 EIP-712 签名并转账退款 |
| 防双花机制 | P0 | 使用 requestCommitment 防止重复退款 |
| 健康检查 | P0 | 查询保证金余额和健康状态 |
| 保证金提取 | P1 | 服务商提取剩余保证金（需保留最低额度）|

**技术规范**：
```solidity
// 核心数据结构
struct RefundClaim {
    bytes32 requestCommitment;  // 请求唯一标识
    uint256 amount;             // 退款金额
}

// EIP-712 Domain
name: "BondedEscrow"
version: "1"
chainId: 84532 (Base Sepolia)

// Request Commitment 计算
requestCommitment = keccak256(
    method,    // HTTP 方法 "GET"
    url,       // 完整 URL
    xpay,      // x-payment 头（hex 编码）
    window     // 时间窗口 "60"
)
```

#### 4.1.2 服务器端（Resource Server）
**功能**：Express 服务，提供付费 API

| 端点 | 方法 | 功能 | 优先级 |
|------|------|------|--------|
| `/escrow` | GET | 返回托管合约地址 | P0 |
| `/premium` | GET | 付费成功场景示例 | P1 |
| `/fail` | GET | 付费失败场景，返回退款授权 | P0 |

**失败请求处理流程**：
```typescript
// 1. 解析 x-payment 头
const decoded = exact.evm.decodePayment(xpay);

// 2. 计算 requestCommitment
const requestCommitment = keccak256(
    encodeAbiParameters([method, url, xpay, window])
);

// 3. 签署 EIP-712 退款授权
const signature = await signRefund(requestCommitment, amount);

// 4. 返回 400 + 退款包
{
    success: false,
    code: "INTERNAL_ERROR",
    requestCommitment: "0x...",
    refund: {
        amount: "1000",
        signature: "0x..."
    }
}
```

#### 4.1.3 客户端（Client）
**功能**：调用付费 API 并处理退款

| 功能点 | 优先级 | 描述 |
|--------|--------|------|
| 托管地址获取 | P0 | 从服务器 `/escrow` 获取合约地址 |
| 健康检查 | P0 | 调用 `isHealthy()` 验证保证金充足 |
| 402 协商支付 | P0 | 标准 x402 支付流程 |
| 退款声明提交 | P0 | 失败时提交 `claimRefund()` 交易 |
| 退款凭证存储 | P1 | 本地保存退款包 JSON |

**客户端流程**：
```typescript
// 1. 预检查
escrowAddress = await GET /escrow
isHealthy = await escrow.isHealthy()
if (!isHealthy) abort()

// 2. 发起支付请求
response = await GET /api/resource {
    headers: { "x-payment": signedPayment }
}

// 3. 处理失败
if (response.status === 400 && response.data.refund) {
    await escrow.claimRefund(
        requestCommitment,
        amount,
        signature
    )
}
```

#### 4.1.4 支付促进者（Facilitator）
**功能**：x402 支付结算服务

| 功能点 | 优先级 | 描述 |
|--------|--------|------|
| 支付验证 | P0 | 验证 x-payment 签名和余额 |
| 资金结算 | P0 | 链上转账处理 |
| 网络支持 | P0 | Base Sepolia 测试网 / Solana Devnet |

#### 4.1.5 Solana 链上程序（Solana Program）
**功能**：Solana 版本的保证金托管程序

| 功能点 | 优先级 | 描述 |
|--------|--------|------|
| 保证金存入 | P1 | 服务商存入 USDC-SPL 作为保证金 |
| 最小保证金验证 | P1 | 确保保证金不低于最低要求 |
| 退款声明处理 | P1 | 验证 Ed25519 签名并转账退款 |
| 防双花机制 | P1 | 使用 PDA 账户防止重复退款 |
| 健康检查 | P1 | 查询保证金余额和健康状态 |
| 保证金提取 | P2 | 服务商提取剩余保证金 |

**技术规范**：
```rust
// 核心数据结构
pub struct RefundClaim {
    pub request_commitment: [u8; 32],  // 请求唯一标识
    pub amount: u64,                   // 退款金额（lamports）
}

pub struct EscrowAccount {
    pub owner: Pubkey,           // 服务商地址
    pub seller_pubkey: Pubkey,   // 服务商签名公钥
    pub token_account: Pubkey,   // USDC-SPL 代币账户
    pub min_bond: u64,           // 最小保证金
    pub bump: u8,                // PDA bump seed
}

// Request Commitment 计算（与 EVM 版本一致）
request_commitment = keccak256(
    method,    // HTTP 方法 "GET"
    url,       // 完整 URL
    xpay,      // x-payment 头（hex 编码）
    window     // 时间窗口 "60"
)

// 签名验证
- 使用 Ed25519 签名（Solana 原生）
- 签名消息格式：request_commitment || amount
- 服务器使用 Solana keypair 签署
```

**关键差异**：
| 特性 | EVM 版本 | Solana 版本 |
|------|----------|-------------|
| 签名算法 | ECDSA (EIP-712) | Ed25519 |
| 防重放 | mapping | PDA 账户 |
| 代币标准 | ERC-20 | SPL Token |
| 账户模型 | 合约存储 | 账户空间租金 |

---

## 5. 技术架构

### 5.1 系统架构图

```
┌─────────────┐         ┌──────────────┐         ┌─────────────┐
│   Client    │◄───────►│  Facilitator │◄───────►│   Server    │
│             │  x402   │              │  x402   │             │
│ client.ts   │ Payment │ facilitator  │ Verify  │ server.ts   │
└──────┬──────┘         └──────────────┘         └──────┬──────┘
       │                                                 │
       │ 1. GET /escrow                                 │
       │───────────────────────────────────────────────►│
       │                                                 │
       │ 2. Check isHealthy()                           │
       │──────────┐                                     │
       │          │                                     │
       │◄─────────┘                                     │
       │                                                 │
       │ 3. Paid Request + x-payment                    │
       │───────────────────────────────────────────────►│
       │                                                 │
       │ 4. Failed Response + Refund Bundle             │
       │◄───────────────────────────────────────────────│
       │                                                 │
       │ 5. claimRefund()                               │
       │──────────┐                                     │
       │          ▼                                     │
       │   ┌──────────────┐                            │
       │   │ BondedEscrow │                            │
       └──►│   Contract   │◄───────────────────────────┘
           │              │     deposit()
           └──────────────┘
                 │
                 ▼
           [USDC Token]
```

### 5.2 技术栈

#### 5.2.1 EVM 技术栈

| 层级 | 技术 | 版本 |
|------|------|------|
| 智能合约 | Solidity | ^0.8.25 |
| 区块链网络 | Base Sepolia | Testnet |
| 代币标准 | ERC-20 (USDC) | - |
| 签名标准 | EIP-712 | - |
| 后端框架 | Express | - |
| 区块链库 | ethers.js | ^6.15.0 |
| 工具库 | viem | - |
| 支付协议 | x402 | ^0.6.6 |
| 语言 | TypeScript | ^5.9.3 |

#### 5.2.2 Solana 技术栈

| 层级 | 技术 | 版本 |
|------|------|------|
| 链上程序 | Rust (Anchor) | ^0.30.0 |
| 区块链网络 | Solana Devnet | Testnet |
| 代币标准 | SPL Token (USDC) | - |
| 签名标准 | Ed25519 | - |
| 后端框架 | Express | - |
| 区块链库 | @solana/web3.js | ^1.95.0 |
| 工具库 | @coral-xyz/anchor | ^0.30.0 |
| 支付协议 | x402 | ^0.6.6 |
| 语言 | TypeScript + Rust | ^5.9.3 |

### 5.3 依赖关系

#### 5.3.1 EVM 依赖
```
Client Dependencies:
├── x402/client (支付头生成)
├── ethers.js (合约交互)
├── viem (工具函数)
└── axios (HTTP 请求)

Server Dependencies:
├── x402-express (支付中间件)
├── ethers.js (签名)
└── viem (编码)

Facilitator Dependencies:
├── @x402-sovereign/core
└── viem/chains
```

#### 5.3.2 Solana 依赖
```
Client Dependencies (Solana):
├── x402/client (支付头生成)
├── @solana/web3.js (程序交互)
├── @solana/spl-token (代币操作)
├── @coral-xyz/anchor (IDL 类型)
└── axios (HTTP 请求)

Server Dependencies (Solana):
├── x402-express (支付中间件)
├── @solana/web3.js (签名生成)
└── tweetnacl (Ed25519 签名)

Program Dependencies (Rust):
├── anchor-lang (程序框架)
├── anchor-spl (SPL Token)
└── solana-program (核心库)
```

---

## 6. 数据模型

### 6.1 EVM 智能合约状态

```solidity
contract BondedEscrow {
    // 不可变配置
    address public owner;                    // 合约所有者（服务商）
    IERC20 public immutable token;          // USDC 代币地址
    address public immutable sellerAddress; // 服务商签名地址

    // 可变状态
    uint256 public minBond;                 // 最小保证金要求
    mapping(bytes32 => bool) public commitmentSettled; // 已处理的请求
}
```

### 6.2 Solana Program 账户结构

```rust
// 托管账户（PDA）
#[account]
pub struct EscrowAccount {
    pub owner: Pubkey,              // 服务商地址 (32 bytes)
    pub seller_pubkey: Pubkey,      // 服务商签名公钥 (32 bytes)
    pub token_account: Pubkey,      // USDC-SPL 账户 (32 bytes)
    pub min_bond: u64,              // 最小保证金 (8 bytes)
    pub bump: u8,                   // PDA bump (1 byte)
}
// Total: 105 bytes + 8 bytes discriminator = 113 bytes

// 退款记录账户（PDA）
#[account]
pub struct RefundRecord {
    pub request_commitment: [u8; 32],  // 请求哈希 (32 bytes)
    pub amount: u64,                   // 退款金额 (8 bytes)
    pub timestamp: i64,                // 时间戳 (8 bytes)
    pub bump: u8,                      // PDA bump (1 byte)
}
// Total: 49 bytes + 8 bytes discriminator = 57 bytes

// PDA Seeds
escrow_pda = find_program_address([
    b"escrow",
    seller_pubkey.as_ref()
])

refund_record_pda = find_program_address([
    b"refund",
    request_commitment.as_ref()
])
```

### 6.3 API 数据格式

#### 6.3.1 托管地址响应
```json
GET /escrow

Response (EVM):
{
    "success": true,
    "chain": "evm",
    "network": "base-sepolia",
    "address": "0x..."
}

Response (Solana):
{
    "success": true,
    "chain": "solana",
    "network": "devnet",
    "programId": "Esc...xyz"
}
```

#### 6.3.2 失败请求响应
```json
GET /fail
Header: x-payment: <signed-payment>

Response (400):
{
    "success": false,
    "code": "INTERNAL_ERROR",
    "requestCommitment": "0xabcd...",
    "refund": {
        "amount": "1000000",
        "signature": "0x1234..."
    }
}
```

#### 6.3.3 退款凭证文件
```json
// refund-0xabcd1234.json
{
    "requestCommitment": "0xabcd...",
    "amount": "1000000",
    "signature": "0x1234..."
}
```

---

## 7. 非功能性需求

### 7.1 性能要求
- 退款声明链上确认时间：< 5 秒（测试网）
- API 响应时间：< 500ms
- 签名生成时间：< 100ms

### 7.2 安全要求
| 需求 | 实现方式 |
|------|----------|
| 签名验证 | EIP-712 标准 + ECDSA 恢复 |
| 防重放攻击 | commitmentSettled mapping |
| 权限控制 | onlyOwner modifier |
| 代币安全 | SafeERC20 library |

### 7.3 可用性要求
- 合约健康检查：客户端发起请求前必须验证
- 错误处理：所有异步操作需要 try-catch
- 日志记录：关键操作输出控制台日志

---

## 8. 环境配置

### 8.1 必需环境变量

#### 8.1.1 EVM 环境变量
```bash
# Facilitator
PRIVATE_KEY=0x...                    # 促进者私钥

# Server
SERVER_PRIVATE_KEY=0x...             # 服务器签名私钥
BOND_ESCROW_ADDRESS=0x...            # 托管合约地址

# Client
CLIENT_PRIVATE_KEY=0x...             # 客户端支付私钥

# Blockchain
RPC_URL=http://localhost:8545        # 本地 Anvil 节点
CHAIN_ID=84532                       # Base Sepolia
```

#### 8.1.2 Solana 环境变量
```bash
# Server (Solana)
SOLANA_KEYPAIR_PATH=/path/to/keypair.json  # 服务器 Solana 密钥对
ESCROW_PROGRAM_ID=Esc...xyz                # 托管程序 ID

# Client (Solana)
SOLANA_CLIENT_KEYPAIR=/path/to/client.json # 客户端 Solana 密钥对

# Blockchain (Solana)
SOLANA_RPC_URL=https://api.devnet.solana.com  # Solana Devnet RPC
SOLANA_CLUSTER=devnet                         # devnet/testnet/mainnet-beta
USDC_MINT=EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v  # USDC-SPL Mint
```

### 8.2 部署流程

#### 8.2.1 EVM 部署
```bash
# 1. 启动本地区块链
anvil --fork-url <base-sepolia-rpc>

# 2. 部署合约（需先配置 contracts/.env）
cd contracts
forge script script/Deploy.s.sol --broadcast

# 3. 更新环境变量 BOND_ESCROW_ADDRESS

# 4. 启动三个服务
Terminal 1: pnpm facilitator
Terminal 2: pnpm server
Terminal 3: pnpm client
```

#### 8.2.2 Solana 部署
```bash
# 1. 安装 Solana CLI 和 Anchor
curl -sSf https://install.solana.com | sh
cargo install --git https://github.com/coral-xyz/anchor anchor-cli

# 2. 配置 Solana 为 devnet
solana config set --url devnet

# 3. 创建并空投 keypair
solana-keygen new -o ~/keypair.json
solana airdrop 2

# 4. 编译和部署 Anchor 程序
cd programs/bonded-escrow-solana
anchor build
anchor deploy

# 5. 更新环境变量 ESCROW_PROGRAM_ID

# 6. 启动服务
Terminal 1: pnpm facilitator
Terminal 2: pnpm server:solana
Terminal 3: pnpm client:solana
```

---

## 9. 测试场景

### 9.1 正常退款流程
```
1. 客户端获取托管地址 ✓
2. 检查托管健康状态 ✓
3. 发起付费请求（失败）✓
4. 接收退款授权签名 ✓
5. 提交链上退款声明 ✓
6. 验证退款到账 ✓
```

### 9.2 异常场景

| 场景 | 预期行为 |
|------|----------|
| 保证金不足 | 客户端中止请求 |
| 重复提交退款 | 合约 revert (AlreadySettled) |
| 签名不匹配 | 合约 revert (InvalidSignature) |
| 托管地址无效 | 客户端抛出错误 |

---

## 10. 已知限制

### 10.1 当前实现的限制
1. **信任假设**：依赖服务器诚实签署退款授权
2. **服务器崩溃**：如果服务器完全崩溃，无法返回签名
3. **未实现提取**：合约 `withdraw()` 功能未完成
4. **单一代币**：只支持 USDC（EVM 和 Solana 各自版本）
5. **固定网络**：EVM 硬编码 Base Sepolia，Solana 需要支持

### 10.2 安全声明
- 合约未经审计，仅供教育用途
- 不适用于生产环境
- 不要使用真实资金

---

## 11. 未来改进方向

### 11.1 短期优化（P0-P1）
- [ ] **P0: 完整实现 Solana 支持**
  - [ ] 开发 Anchor 程序（bonded-escrow）
  - [ ] Solana 客户端实现
  - [ ] Solana 服务器端签名逻辑
  - [ ] 集成测试（EVM + Solana）
- [ ] P1: 实现合约 `withdraw()` 功能（EVM 和 Solana）
- [ ] P1: 添加服务器端错误处理
- [ ] P1: 统一使用单一区块链库（ethers 或 viem）
- [ ] P1: 提取共享工具函数（requestCommitment 计算）
- [ ] P1: 添加 TypeScript 类型定义

### 11.2 中期增强（P2）
- [ ] 支持多种代币（ETH, DAI, SOL 等）
- [ ] 更多 EVM 链支持（Ethereum, Optimism, Arbitrum 等）
- [ ] 超时自动退款机制
- [ ] 链下仲裁系统集成
- [ ] 服务器信誉评分系统
- [ ] 跨链退款桥接

### 11.3 长期规划（P3）
- [ ] 去中心化预言机验证服务交付
- [ ] ZK 证明服务质量
- [ ] 保险池机制
- [ ] DAO 治理
- [ ] 跨链退款支持

---

## 12. 技术参考

### 12.1 标准和协议

#### 12.1.1 EVM 标准
- [EIP-712: Typed structured data hashing](https://eips.ethereum.org/EIPS/eip-712)
- [ERC-20 Token Standard](https://eips.ethereum.org/EIPS/eip-20)
- [x402 Payment Protocol](https://github.com/coinbase/x402)

#### 12.1.2 Solana 标准
- [SPL Token Program](https://spl.solana.com/token)
- [Anchor Framework](https://www.anchor-lang.com/)
- [Solana Program Library](https://github.com/solana-labs/solana-program-library)
- [Ed25519 Signature Scheme](https://ed25519.cr.yp.to/)

### 12.2 相关文档
- `README.md` - 用户使用指南
- `contracts/src/BondedEscrow.sol` - 合约实现
- `src/client.ts` - 客户端参考实现
- `src/server.ts` - 服务端参考实现

---

## 13. 关键决策记录

| 日期 | 决策 | 原因 |
|------|------|------|
| - | 使用 EIP-712 签名（EVM） | 标准化、安全、链上可验证 |
| - | 使用 Ed25519 签名（Solana） | Solana 原生签名算法，高性能 |
| - | 选择 USDC 作为保证金 | 稳定币，避免波动风险，EVM 和 Solana 都支持 |
| - | Base Sepolia + Solana Devnet | 低 gas 费，适合频繁测试，覆盖两大生态 |
| - | 保证金托管模式 | 简单、有效、无需复杂仲裁 |
| - | Request Commitment 设计 | 唯一标识请求，防止重放攻击，两链通用 |
| - | Anchor 框架（Solana） | 简化开发、类型安全、社区标准 |
| - | PDA 账户模式（Solana） | 无需用户管理账户，程序派生地址 |

---

## 附录

### A. 术语表

#### A.1 通用术语
- **x402**: HTTP 402 Payment Required 协议扩展
- **Request Commitment**: 请求唯一标识哈希（两链通用）
- **Bonded Escrow**: 保证金托管
- **Facilitator**: 支付促进者/结算方

#### A.2 EVM 术语
- **EIP-712**: 以太坊结构化数据签名标准
- **ERC-20**: 以太坊代币标准
- **ECDSA**: 椭圆曲线数字签名算法

#### A.3 Solana 术语
- **SPL Token**: Solana Program Library 代币标准
- **Anchor**: Solana 智能合约开发框架
- **PDA**: Program Derived Address，程序派生地址
- **Ed25519**: Solana 使用的签名算法
- **Lamports**: Solana 的最小单位（1 SOL = 10^9 lamports）

### B. 联系方式
- GitHub: [项目仓库]
- 文档: `README.md`

---

**文档版本**: 2.0
**最后更新**: 2025-10-30
**状态**: 概念验证阶段（EVM 实现完成，Solana 实现规划中）
**变更日志**:
- v2.0: 添加 Solana 区块链支持需求
- v1.0: 初始版本（仅 EVM）
