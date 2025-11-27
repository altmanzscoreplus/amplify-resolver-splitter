# Amplify Resolver Splitter

> Copyright  
> **Business Compass LLC — All Rights Reserved 2007–2025**

Amplify Gen 1

A utility script to prevent AWS Amplify GraphQL APIs from getting stuck with the CloudFormation error:

> `Limit on the number of resources in a single stack operation exceeded`

This error occurs when a single CloudFormation operation touches more than 2,500 resources, which can happen in large Amplify GraphQL schemas. This script:

1. Compiles the Amplify GraphQL API.
2. Scans the generated `build/stacks` templates.
3. Automatically generates a `transform.conf.json` with **stack mappings for all resolvers**.
4. Runs `amplify push` to deploy with safer, split resolver stacks.

---

## ✨ Features

- ✅ **Prevents** the CloudFormation 2,500-resource-touch issue for large schemas  
- ✅ Automatically **maps every resolver** to its own stack using `StackMapping`  
- ✅ **Auto-detects**:
  - Project directory (defaults to current directory)
  - API name (if only one API exists under `amplify/backend/api`)
- ✅ Provides **CLI options** to override defaults  
- ✅ Logs all operations to a log file (path configurable)

---

## 📦 Requirements

- Bash (Linux, macOS, WSL, etc.)
- AWS Amplify CLI installed and configured
- An existing Amplify project with a GraphQL API

---

## 🔧 Installation

1. Save the script as:

   ```bash
   amplify-resolver-splitter.sh


🚀 Usage

From your Amplify project root:

./amplify-resolver-splitter.sh


Or, if installed in your $PATH:

amplify-resolver-splitter

Command-Line Options
Usage: amplify-resolver-splitter.sh [options]

Options:
  -p, --project-dir <dir>   Root directory of your Amplify project
                            (default: current directory)
  -a, --api-name <name>     Name of the Amplify API (folder under amplify/backend/api/)
                            (default: auto-detect if only one API exists)
  -l, --log-file <path>     Path to log file
                            (default: \$PROJECT_DIR/amplify-resolver-splitter.log)
  -h, --help                Show help

Examples

Use defaults (project dir = current, API auto-detected if only one exists):

./amplify-resolver-splitter.sh


Specify project directory explicitly:

./amplify-resolver-splitter.sh -p ~/projects/test


Specify project directory and API name:

./amplify-resolver-splitter.sh \
  -p ~/projects/test \
  -a test


Custom log file:

./amplify-resolver-splitter.sh \
  -p ~/projects/test \
  -a test \
  -l ~/logs/test-resolver-splitter.log

🧠 How It Works

GraphQL Compile

Runs:

amplify api gql-compile


This generates CloudFormation templates under:

amplify/backend/api/<api-name>/build/stacks/


Resolver Extraction

The script scans each *.json file in build/stacks and looks for logical IDs that match:

Get*Resolver
List*Resolver
Create*Resolver
Update*Resolver
Delete*Resolver


Stack Mapping

It generates a transform.conf.json in:

amplify/backend/api/<api-name>/transform.conf.json


Example:

{
  "Version": 5,
  "ElasticsearchWarning": true,
  "StackMapping": {
    "CreateUserResolver": "UserModel",
    "UpdateUserResolver": "UserModel",
    "GetOrderResolver": "OrderModel"
  }
}


This tells Amplify to place each resolver in the stack corresponding to its model file, reducing the number of resources touched in a single operation.

amplify push

Finally, the script runs:

amplify push -y


using the new stack mapping configuration.

📝 Logging

By default, logs are written to:

$PROJECT_DIR/amplify-resolver-splitter.log


Sample log snippet:

[2025-11-27T12:34:56] Starting amplify-resolver-splitter
[2025-11-27T12:34:56] PROJECT_DIR = /home/user/projects/test
[2025-11-27T12:34:56] API_NAME    = test
[2025-11-27T12:34:57] Running: amplify api gql-compile
[2025-11-27T12:35:10] transform.conf.json created at: /home/user/projects/test/amplify/backend/api/test/transform.conf.json
[2025-11-27T12:35:10] Total stack files scanned : 24
[2025-11-27T12:35:10] Total resolvers mapped    : 120
[2025-11-27T12:35:45] SUCCESS: Resolvers split into stacks and 'amplify push' completed successfully.


You can change the log file path with -l / --log-file.

⚠️ Notes & Limitations

The script assumes resolver logical IDs follow Amplify’s typical naming convention:

Get*Resolver, List*Resolver, Create*Resolver, Update*Resolver, Delete*Resolver.

If no resolvers are found, it will still generate a valid transform.conf.json but will log a warning.

For projects with multiple APIs, you must specify -a <api-name>.

📄 License

This script and associated documentation are proprietary.

Business Compass LLC — All Rights Reserved 2007–2025