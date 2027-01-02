"""Add or remove a restricted login to the RPC API of Dojo's Bitcoin Core, in its bitcoin.conf file.

It's run inside the bitcoind container. Dojo doesn't have that file, as it uses command line options, which are added to it.
Arguments: path of bitcoin.conf, name of the user, and its allowed methods separated by commas (or nothing to remove it).
The password is in the RPC_PASSWORD environment variable.
Prints "changed" if Bitcoin Core has to be restarted.
"""

import hmac
import os
import re
import secrets
import sys

path, user, methods = sys.argv[1:]
begin = f"# BEGIN {user}, added by dojo-installer"
end = f"# END {user}"


def get_hash(salt):
    return hmac.new(salt.encode(), os.environ["RPC_PASSWORD"].encode(), "SHA256").hexdigest()


old = ""
if os.path.exists(path):
    with open(path, encoding="utf-8") as file:
        old = file.read()

# Keep the salt, so that nothing changes if the password is the same
salt = re.search(rf"^rpcauth={re.escape(user)}:([0-9a-f]+)\$", old, re.MULTILINE)
salt = salt.group(1) if salt else secrets.token_hex(16)
new = re.sub(rf"^{re.escape(begin)}\n.*?^{re.escape(end)}\n", "", old, flags=re.MULTILINE | re.DOTALL)

if methods:
    # Without rpcwhitelistdefault, the users without a list (such as the one of Dojo) wouldn't be allowed to do anything.
    # This is added at the beginning, as the file could end with a section which is only for one network.
    new = f"""{begin}
rpcauth={user}:{salt}${get_hash(salt)}
rpcwhitelist={user}:{methods}
rpcwhitelistdefault=0
{end}
""" + new

if new != old:
    temporary = path + ".new"
    with open(os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as file:
        file.write(new)
    os.replace(temporary, path)
    print("changed")
