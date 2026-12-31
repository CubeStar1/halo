"""Let the OpenAI library load while the Worker starts. Import before anything that uses it.

It makes a random key as it loads, which Workers refuse at startup because the
started state is copied. This allows that one call, then replaces the key with
a properly random one before the first request. Halo never uses the key: it is
for Amazon Bedrock. workers-runtime-sdk patches other packages the same way.
"""

import os
from contextlib import contextmanager

from _cloudflare.allow_entropy import allow_bad_entropy_calls
from _cloudflare.import_patch_manager import register_before_first_request, register_exec_patch


@register_exec_patch("openai.lib.bedrock")
@contextmanager
def _load(module):
    with allow_bad_entropy_calls(1):
        yield


@register_before_first_request("openai.lib.bedrock")
def _new_key(module):
    module._LEGACY_SIGNATURE_KEY = os.urandom(32)
