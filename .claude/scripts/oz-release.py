#!/usr/bin/env python3
"""Make an OnzeMenu release. The release skill (.claude/skills/release) explains the process.

usage: oz-release.py status
       oz-release.py scan [--accept ID ...]
       oz-release.py prepare VERSION --summary "What changed" --trailer "Co-Authored-By: ..." [--accept ID ...]
       oz-release.py push VERSION [--accept ID ...]
       oz-release.py verify VERSION

status   what a release would contain, and anything that would block it
scan     look for personal information in everything a push would publish
prepare  scan, bump the version on both branches, test, fast-forward main, tag, build both
         .plasmoid files and draft the release notes. Local only. The bump and the tests happen
         in temporary worktrees, so a failed test leaves the branches untouched.
push     scan again (now with the tags and notes), check the packages, push without forcing
verify   compare the published GitHub release with the local files

Packages and notes go to ../OnzeMenu-releases next to the repo, or to $OZ_RELEASES.
"""
import argparse
import glob
import hashlib
import json
import os
import platform
import pwd
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..'))
OUT = os.environ.get('OZ_RELEASES') or os.path.join(os.path.dirname(REPO), 'OnzeMenu-releases')
UPSTREAM = 'acd2821'                     # the last Plasma 5 commit
BUILDS = [('plasma6-port', ''), ('enhancements', '-enhanced')]
BRANCHES = ['main', 'plasma6-port', 'enhancements']
PUBLIC_NAME = 'dont4get2foss'            # the maintainer's public identity, allowed everywhere
TODO = 'TODO'


def die(msg):
    sys.exit(f'STOP: {msg}')


def run(*cmd, cwd=REPO, ok=False, env=None):
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, env=env)
    if p.returncode and not ok:
        die(f"{' '.join(cmd[:3])}... failed:\n{(p.stdout + p.stderr).decode(errors='replace')}")
    return p.stdout.decode('utf-8', errors='replace').strip()


def git(*args, **kw):
    return run('git', *args, **kw)


def succeeds(*args):
    return subprocess.run(['git', *args], cwd=REPO, capture_output=True).returncode == 0


def tag_exists(tag):
    return succeeds('rev-parse', '-q', '--verify', f'refs/tags/{tag}')


def key(version):
    return tuple(int(n) for n in version.split('.'))


def previous(before=None):
    """The newest version with a tag (older than `before`, if given)."""
    tags = [t[1:] for t in git('tag', '-l', 'v*').split() if re.fullmatch(r'v\d+(\.\d+)+', t)]
    tags = [t for t in tags if before is None or key(t) < key(before)]
    if not tags:
        die('no earlier version tag found')
    return max(tags, key=key)


# ---------------------------------------------------------------- personal information scan

def private_terms():
    """(label, regex) pairs. Values come from this machine at run time: never write one here."""
    terms = []

    def add(label, value, flags=re.I):
        value = (value or '').strip()
        if len(value) >= 3:
            terms.append((label, re.compile(r'(?<![A-Za-z0-9])' + re.escape(value) + r'(?![A-Za-z0-9])', flags)))

    def pattern(label, regex, flags=0):
        terms.append((label, re.compile(regex, flags)))

    def read(path):
        try:
            with open(path, errors='replace') as f:
                return f.read()
        except OSError:
            return ''

    # Keys and tokens
    pattern('private key', r'BEGIN [A-Z ]*PRIVATE KEY')
    pattern('SSH public key', r'(ssh-(ed25519|rsa|dss)|ecdsa-sha2-\S+) [A]AAA')
    pattern('key fingerprint', r'SHA256:[A-Za-z0-9+/]{30,}')
    pattern('access token', r'gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,}|glpat-[\w-]{15,}'
                            r'|sk-[\w-]{20,}|AKIA[A-Z0-9]{16}|xox[abp]-[\w-]{10,}')
    ssh = os.path.expanduser('~/.ssh')
    for path in glob.glob(ssh + '/*'):
        name = os.path.basename(path)
        if name.split('.')[0] in ('known_hosts', 'config', 'authorized_keys', 'environment'):
            continue
        stem = re.sub(r'\.pub$', '', name)
        if os.path.isfile(path) and stem.isalpha():
            # A key named after an ordinary word or a website: only flag it where a key is meant.
            pattern('SSH key name', r'(IdentityFile|identity|-i|\bkey( named| called)?)[\s:=`"\']+(\S*/)?'
                    + re.escape(stem) + r'\b', re.I)
        elif os.path.isfile(path):
            add('SSH key name', stem)
        if name.endswith('.pub'):
            fields = read(path).split()
            if len(fields) > 1:
                add('SSH key contents', fields[1], 0)
            comment = ' '.join(fields[2:])
            if comment != git('config', 'user.email'):       # judged by the email rule instead
                add('SSH key comment', comment)
    pattern('SSH key name', r'\.ssh/(?!config\b|known_hosts\b)[\w-]+')

    # Environment variables. Desktop and locale basics are generic, and paths under a home
    # directory are caught below.
    generic = re.compile(r'^(XDG_|KDE_|QT_|GTK|LC_|LANG|TERM|COLORTERM|SHELL$|EDITOR$|VISUAL$|PAGER$'
                         r'|DESKTOP_SESSION$|WAYLAND_|DISPLAY$|PLASMA_|SHLVL$|_$|OZ_'
                         r'|HOME$|PWD$|OLDPWD$|USER$|LOGNAME$)')
    for name, value in os.environ.items():
        secret = re.search(r'KEY|TOKEN|SECRET|PASS|AUTH|CREDENTIAL', name, re.I)
        if (secret and len(value) >= 6) or (len(value) >= 10 and not generic.match(name)
                                            and not value.startswith(('/usr', '/bin', '/etc', '/opt'))):
            add(f'value of ${name}', value, 0)

    # Who and where
    me = pwd.getpwuid(os.getuid())
    add('login name', me.pw_name)
    full = me.pw_gecos.split(',')[0]
    if full.lower() != me.pw_name.lower():
        add('full name', full)
    pattern('home directory path', r'/home/(?!(user|USER|you|username)\b)[\w.-]+')
    add('host name', platform.node())
    zone = os.path.realpath('/etc/localtime').split('zoneinfo/')[-1]
    if '/' in zone:
        add('time zone', zone)
        add('time zone city', zone.split('/')[-1].replace('_', ' '))

    # The machine
    release = dict(re.findall(r'^(ID|NAME)="?([^"\n]+)', read('/etc/os-release'), re.M))
    add('distribution', release.get('ID'))
    add('distribution', release.get('NAME'))
    add('kernel version', platform.release())
    cpu = re.search(r'model name\s*:\s*(.+)', read('/proc/cpuinfo'))
    add('CPU model', cpu and cpu.group(1))
    for item in ('product_name', 'board_name'):
        add('computer model', read(f'/sys/class/dmi/id/{item}'))
    pattern('display connector', r'\b(e?DP|HDMI(-[A-Z])?|DVI(-[A-Z])?)-\d\b')
    pattern('private network address', r'\b(192\.168|10\.\d{1,3}|172\.(1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}\b')
    pattern('MAC address', r'\b([0-9a-f]{2}:){5}[0-9a-f]{2}\b', re.I)
    return terms


EMAIL = re.compile(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)*\.[A-Za-z]{2,}')


def public_emails():
    """Addresses already in the upstream project, plus the public identity's and noreply ones."""
    known = set(EMAIL.findall(git('grep', '-hIE', '@', UPSTREAM, ok=True)))
    known.update(git('log', '--format=%ae%n%ce', UPSTREAM).split())
    mine = git('config', 'user.email')
    if mine.split('@')[0] == PUBLIC_NAME:
        known.add(mine)
    return {e.lower() for e in known}


def published_pieces(version=None):
    """Yield (where, line) for everything the next push would make public."""
    # Whatever is on origin is public already. Also cover everything since the last release, so
    # that commits pushed in between get checked before they are announced.
    prev = previous(before=version)
    seen = set()
    for branch, suffix in BUILDS:
        for sha in git('rev-list', f'v{prev}{suffix}..{branch}').split():
            seen.add(sha)
    for sha in git('rev-list', *BRANCHES, '--not', '--remotes=origin').split():
        seen.add(sha)
    for sha in seen:
        short = sha[:7]
        yield f'{short} author', git('show', '-s', '--format=%an <%ae>', sha)
        yield f'{short} committer', git('show', '-s', '--format=%cn <%ce>', sha)
        for line in git('show', '-s', '--format=%B', sha).splitlines():
            yield f'{short} message', line
        # Every commit's own diff, not just the end result: a line added and later removed is
        # still in the history. --text covers binary files such as .mo catalogs.
        path, header = '?', True
        diff = git('show', '-m', '--format=', '-U0', '--text', '--no-textconv', '--no-ext-diff', '--no-renames', sha)
        for line in diff.split('\n'):
            if line.startswith('diff --git '):
                header = True
            elif line.startswith('@@'):
                header = False
            elif header and line.startswith('+++ '):
                path = line[6:]
                if path != 'ev/null':
                    yield f'{short} file name', path
                    if re.search(r'\.(png|jpe?g|gif|webp|svgz|pdf|mp4|webm)$', path, re.I):
                        yield f'{short} {path}', IMAGE
            elif not header and line.startswith('+'):
                yield f'{short} {path}', line[1:]
    if version:
        for _, suffix in BUILDS:
            tag = f'v{version}{suffix}'
            if tag_exists(tag):
                for line in git('cat-file', 'tag', tag).splitlines():
                    yield f'tag {tag}', re.sub(r'^(tagger .*>) \d+ [+-]\d+$', r'\1', line)
        if os.path.exists(notes_path(version)):
            with open(notes_path(version)) as f:
                for line in f:
                    yield 'release notes', line.rstrip('\n')


IMAGE = '\0image'


def scan(accept, version=None):
    terms, emails, found = private_terms(), public_emails(), {}

    def report(label, where, line, masked):
        ident = hashlib.sha256(f'{label}\0{where}\0{line}'.encode()).hexdigest()[:10]
        found[ident] = (label, where, masked)

    pieces = 0
    for where, line in published_pieces(version):
        pieces += 1
        if line == IMAGE:
            report('image (look at it, and check its metadata)', where, line, '')
            continue
        masked, labels = line, []
        for label, rx in terms:
            if rx.search(line):
                labels.append(label)
                masked = rx.sub(f'<{label}>', masked)
        for email in EMAIL.findall(line):
            if email.lower() not in emails and not email.lower().startswith('noreply@'):
                labels.append('email address')
                masked = masked.replace(email, '<email address>')
        if where.endswith((' author', ' committer')) and not line.startswith(PUBLIC_NAME + ' <'):
            labels.append('git identity')
            masked = '<git identity>'
        for label in dict.fromkeys(labels):
            report(label, where, line, masked.strip()[:160])
    left = {i: f for i, f in found.items() if i not in accept}
    for ident, (label, where, masked) in sorted(left.items(), key=lambda kv: kv[1]):
        print(f'  [{ident}] {label}: {where}: {masked}')
    print(f'scan: {pieces} lines checked, {len(left)} possible leak(s), {len(found) - len(left)} accepted')
    if left:
        die('review each finding. Matches are masked. Fix real leaks before pushing; pass '
            '--accept ID only for ones the user has approved.')


# ---------------------------------------------------------------- status

def unpicked():
    """plasma6-port fixes with no commit of the same subject on enhancements."""
    have = set(git('log', '--format=%s', f'{UPSTREAM}..enhancements').splitlines())
    return [l for l in git('log', '--format=%h %s', f'{UPSTREAM}..plasma6-port').splitlines()
            if l.split(' ', 1)[1] not in have and not re.search(r' (Revert "|Set the widget version)', l)]


def missing_notices():
    bad = []
    for branch, _ in BUILDS:
        for f in git('diff', '--name-only', '--diff-filter=M', UPSTREAM, branch, '--', 'package').split('\n'):
            if f and not f.endswith(('metadata.json', '.mo')):
                if f'Modified by {PUBLIC_NAME}' not in git('show', f'{branch}:{f}'):
                    bad.append(f'{branch}:{f}')
    return bad


def preflight():
    """Problems that block a release."""
    git('fetch', '-q', '--tags', 'origin')
    problems = []
    if git('status', '--porcelain'):
        problems.append('the working tree has uncommitted changes')
    for b in BRANCHES:
        if not succeeds('merge-base', '--is-ancestor', f'origin/{b}', b):
            problems.append(f'origin/{b} has commits that local {b} lacks')
    if not succeeds('merge-base', '--is-ancestor', 'main', 'plasma6-port'):
        problems.append('main cannot be fast-forwarded to plasma6-port')
    problems += [f'no "Modified by" notice (GPL-2 section 2a): {f}' for f in missing_notices()]
    return problems


def status(_):
    problems = preflight()
    prev = previous()
    for branch, suffix in BUILDS:
        print(f'\n{branch} since v{prev}{suffix}:')
        print(git('log', '--reverse', '--format=  %h %s', f'v{prev}{suffix}..{branch}') or '  (nothing)')
    for line in unpicked():
        print(f'\nnot on enhancements under the same subject: {line}')
    print()
    for p in problems:
        print('blocked:', p)
    print('ready' if not problems else f'{len(problems)} problem(s)')


# ---------------------------------------------------------------- prepare

def bump(tree, new):
    """Set the version in metadata.json and MODIFICATIONS. Returns True if anything changed."""
    path = os.path.join(tree, 'package/metadata.json')
    text = open(path).read()
    old = json.loads(text)['KPlugin']['Version']
    if old == new:
        return False
    for path, a, b in ((path, f'"Version": "{old}"', f'"Version": "{new}"'),
                       (os.path.join(tree, 'package/MODIFICATIONS'), f'  {old}, website of this fork.',
                        f'  {new}, website of this fork.')):
        text = open(path).read()
        if text.count(a) != 1:
            die(f'expected {a!r} exactly once in {os.path.basename(path)}')
        with open(path, 'w') as f:
            f.write(text.replace(a, b))
    return True


def widget_tests(trees, work):
    """Smoke and Leave button tests for both branches, all at once in separate invisible sessions."""
    noconfirm = os.path.join(work, 'noconfirm')
    os.makedirs(noconfirm)
    with open(os.path.join(noconfirm, 'ksmserverrc'), 'w') as f:
        f.write('[General]\nconfirmLogout=false\n')
    prompt, shutdown = 'OZT MOCK requestLogoutPrompt called', 'OZT MOCK requestShutdown called'
    jobs = []
    for (branch, suffix), tree in zip(BUILDS, trees):
        # enhancements clicks twice: with its setting off (always prompts), then on.
        first = [prompt] if suffix else []
        jobs += [(branch, tree, 'smoke', None, None),
                 (branch, tree, 'leave-button', None, first + [prompt]),
                 (branch, tree, 'leave-button', noconfirm, first + [shutdown])]

    def one(n_job):
        n, (branch, tree, name, config, calls) = n_job
        env = dict(os.environ, OZ_WORK=os.path.join(work, f'run{n}'))
        env.pop('OZ_ISO_CONFIG', None)
        if config:
            # A private copy, so parallel runs don't write to the same config.
            env['OZ_ISO_CONFIG'] = shutil.copytree(config, os.path.join(work, f'config{n}'))
        s = os.path.join(tree, '.claude/scripts')
        out = run(s + '/oz-run.sh', '--headless', f'{s}/examples/{name}.js', '14', '-l', 'bottomedge', '-f', 'horizontal',
                  cwd=tree, ok=True, env=env)
        want = ['OZT DONE']
        if name == 'smoke':
            want += ['OZT MENU visible true', 'OZT FOOTER true', r'OZT ALLAPPS sections [1-9]\d* entries [1-9]',
                     r'OZT SEARCH runners .*:[1-9]']
        bad = [w for w in want if not re.search(w, out)]
        bad += re.findall(r'.*(?:TypeError|ReferenceError|SyntaxError).*', out)
        if calls is not None and re.findall(r'OZT MOCK \w+ called', out) != calls:
            bad.append(f'expected Leave calls {calls}')
        label = f"{branch}: {name}{' (logout confirmation off)' if config else ''}"
        return label, bad, out

    failed = False
    with ThreadPoolExecutor(len(jobs)) as pool:
        for label, bad, out in pool.map(one, enumerate(jobs)):
            print(f"  {'FAIL' if bad else 'pass'}  {label}")
            if bad:
                failed = True
                print('        problems:', bad, '\n' + out)
    if failed:
        die('tests failed; no branch, tag or package was changed')


def package_path(version, suffix):
    return os.path.join(OUT, f'OnzeMenu-{version}{suffix}.plasmoid')


def notes_path(version):
    return os.path.join(OUT, f'RELEASE-NOTES-v{version}.md')


def archive(tag, path):
    # The commit's date instead of the current time makes the file reproducible.
    git('archive', '--format=zip', '-9', f"--mtime={git('log', '-1', '--format=%cI', tag)}", '-o', path, f'{tag}:package')


def sha256(path):
    with open(path, 'rb') as f:
        return hashlib.sha256(f.read()).hexdigest()


def check_packages(version):
    """Each package must rebuild byte for byte from its tag, report its version and install."""
    with tempfile.TemporaryDirectory(prefix='onzemenu-pkg-') as tmp:
        for _, suffix in BUILDS:
            path, again = package_path(version, suffix), os.path.join(tmp, f'again{suffix}.zip')
            archive(f'v{version}{suffix}', again)
            if sha256(path) != sha256(again):
                die(f'{path} does not match tag v{version}{suffix}')
            with zipfile.ZipFile(path) as z:
                if z.testzip():
                    die(f'{path} is damaged')
                if json.loads(z.read('metadata.json'))['KPlugin']['Version'] != version + suffix:
                    die(f'{path} reports the wrong version')
                for name in ('COPYING', 'MODIFICATIONS'):
                    z.getinfo(name)
            root = os.path.join(tmp, f'install{suffix}')
            os.makedirs(root)
            run('kpackagetool6', '-t', 'Plasma/Applet', '-i', path, '-p', root)
            if not os.path.exists(os.path.join(root, 'OnzeMenu/metadata.json')):
                die(f'{path} did not install')
            print(f'  {os.path.basename(path)}: matches its tag, installs')


def checksums(version):
    return [f'{sha256(package_path(version, s))}  {os.path.basename(package_path(version, s))}' for _, s in BUILDS]


def draft_notes(version, prev, summary):
    def commits(branch, suffix):
        return git('log', '--reverse', '--format=- %h %s', f'v{prev}{suffix}..{branch}')
    text = f'''# OnzeMenu 11 v{version}: {summary}

{TODO}: one or two sentences on what kind of release this is, for **KDE Plasma 6**.

## Install

1. Download `OnzeMenu-{version}.plasmoid` below.
2. Install it:
   ```bash
   # Upgrade from an earlier version
   kpackagetool6 -t Plasma/Applet -u OnzeMenu-{version}.plasmoid
   # First install
   kpackagetool6 -t Plasma/Applet -i OnzeMenu-{version}.plasmoid
   ```
3. If you upgraded, restart Plasma to load the new version: `plasmashell --replace &`.
   On a first install, right-click your panel, choose **Add or Manage Widgets**, and add
   **OnzeMenu 11**.

**Requires** Plasma 6.0 or later. No extra packages are needed.

## Changes
{TODO}: rewrite for users, then delete this list. Commits since v{prev}:
{commits('plasma6-port', '')}

## Known issues
{TODO}: from "Known open issues" in CLAUDE.md.

## Also available: v{version}-enhanced
`OnzeMenu-{version}-enhanced.plasmoid` is this release plus the improvements from the
[`enhancements`](https://github.com/{slug()}/tree/enhancements) branch (tag
`v{version}-enhanced`).

{TODO}: what is new since v{prev}-enhanced, then what it already had. Delete this list:
{commits('enhancements', '-enhanced')}

Install it the same way as above; it replaces the standard build, and Plasma shows its version as
`{version}-enhanced`. To switch back, run `kpackagetool6 -t Plasma/Applet -u OnzeMenu-{version}.plasmoid`.

## AI usage

This release was developed with [Claude Code](https://claude.com/claude-code), Anthropic's AI coding
assistant, under the maintainer's direction. Commits written with the assistant carry a
`Co-Authored-By: Claude` trailer. See the README for details.

## Credits
Onze Menu was created by [adhec](https://github.com/adhec/OnzeMenuKDE), based on KDE's
Kicker/Dashboard launcher. Licensed under GPL-2.0+.

---

SHA-256 checksums:
```
''' + '\n'.join(checksums(version)) + '\n```\n'
    with open(notes_path(version), 'w') as f:
        f.write(text)


def prepare(a):
    version, prev = a.version, previous()
    if key(version) <= key(prev):
        die(f'{version} is not newer than {prev}')
    problems = preflight()
    if problems:
        die('\n  '.join(['not ready:'] + problems))
    for _, suffix in BUILDS:
        if tag_exists(f'v{version}{suffix}') or os.path.exists(package_path(version, suffix)):
            die(f'v{version}{suffix} already has a tag or a package')
    if os.path.exists(notes_path(version)):
        die(f'{notes_path(version)} already exists')
    if not git('rev-list', f'v{prev}..plasma6-port'):
        die(f'plasma6-port has no commits since v{prev}')
    print('personal information:')
    scan(a.accept)

    work = tempfile.mkdtemp(prefix='onzemenu-release-')
    trees, heads = [], []
    try:
        for branch, suffix in BUILDS:
            tree = os.path.join(work, branch)
            git('worktree', 'add', '-q', '--detach', tree, branch)
            trees.append(tree)
            if bump(tree, version + suffix):
                git('commit', '-q', '-a', '-m', f'Set the widget version to {version}{suffix}', '-m',
                    f"Match the v{version}{suffix} release tag, so that Plasma's widget info tells this\n"
                    'build apart from earlier ones.', '-m', a.trailer, cwd=tree)
            heads.append(git('rev-parse', 'HEAD', cwd=tree))
        print('tests:')
        widget_tests(trees, work)
    finally:
        for tree in trees:
            git('worktree', 'remove', '--force', tree, ok=True)
        shutil.rmtree(work, ignore_errors=True)

    # Tests passed. Move the branches forward; the checked-out one has to update its files too.
    current = git('rev-parse', '--abbrev-ref', 'HEAD')
    for branch, head in (('plasma6-port', heads[0]), ('main', heads[0]), ('enhancements', heads[1])):
        if branch == current:
            git('merge', '-q', '--ff-only', head)
        else:
            git('fetch', '-q', '.', f'{head}:{branch}')      # refuses anything but a fast-forward
    git('tag', '-a', f'v{version}', heads[0], '-m', f'OnzeMenu 11 v{version}: {a.summary}')
    git('tag', '-a', f'v{version}-enhanced', heads[1], '-m',
        f'OnzeMenu 11 v{version}-enhanced: v{version} plus the enhancements branch improvements')
    os.makedirs(OUT, exist_ok=True)
    for _, suffix in BUILDS:
        archive(f'v{version}{suffix}', package_path(version, suffix))
    print('packages:')
    check_packages(version)
    draft_notes(version, prev, a.summary)
    print(f'\nPrepared v{version} locally; nothing is pushed.\nNow finish the {TODO}s in {notes_path(version)}')


# ---------------------------------------------------------------- push, verify

def push(a):
    version = a.version
    for (branch, suffix) in BUILDS:
        tag = f'v{version}{suffix}'
        if not tag_exists(tag):
            die(f'no tag {tag}; run prepare first')
        if git('rev-parse', f'{tag}^{{commit}}') != git('rev-parse', branch):
            die(f'{branch} has moved since {tag} was made')
    if git('rev-parse', 'main') != git('rev-parse', 'plasma6-port'):
        die('main and plasma6-port differ')
    if not os.path.exists(notes_path(version)):
        die('there are no release notes')
    notes = open(notes_path(version)).read()
    if TODO in notes:
        die(f'{notes_path(version)} still has {TODO}s')
    if any(line not in notes for line in checksums(version)):
        die('the checksums in the release notes are wrong')
    print('packages:')
    check_packages(version)
    print('personal information:')
    scan(a.accept, version)
    print(git('push', '--atomic', '--porcelain', 'origin', *BRANCHES, f'v{version}', f'v{version}-enhanced'))
    remote = dict(reversed(l.split('\t')) for l in git('ls-remote', 'origin').splitlines())
    for ref in [f'refs/heads/{b}' for b in BRANCHES] + [f'refs/tags/v{version}{s}' for _, s in BUILDS]:
        if remote.get(ref) != git('rev-parse', ref):
            die(f'{ref} on origin does not match')
    print(f'''
Pushed. The user publishes the release on GitHub:
  https://github.com/{slug()}/releases/new?tag=v{version}
  description: {notes_path(version)}
  attach:      {package_path(version, '')}
               {package_path(version, '-enhanced')}''')


def slug():
    return re.sub(r'^.*[:/]([^/]+/[^/]+?)(\.git)?$', r'\1', git('remote', 'get-url', 'origin'))


def verify(a):
    url = f'https://api.github.com/repos/{slug()}/releases/tags/v{a.version}'
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'release-check'}), timeout=20) as r:
            release = json.load(r)
    except urllib.error.HTTPError as e:
        die(f'v{a.version} is not published yet' if e.code == 404 else str(e))
    bad = []
    assets = {x['name']: x.get('digest') for x in release['assets']}
    for line in checksums(a.version):
        digest, name = line.split()
        if name not in assets:
            bad.append(f'{name} is not attached')
        elif assets[name] != f'sha256:{digest}':
            bad.append(f'the attached {name} is not the local file')
        if line not in (release['body'] or ''):
            bad.append(f'the description has a wrong or missing checksum for {name}')
    if bad:
        die('\n  '.join(['problems with the published release:'] + bad))
    print(f"{release['html_url']}: both packages and their checksums match")


ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
sub = ap.add_subparsers(dest='cmd', required=True)
for name, fn in (('status', status), ('scan', lambda a: scan(a.accept)), ('prepare', prepare),
                 ('push', push), ('verify', verify)):
    p = sub.add_parser(name)
    p.set_defaults(fn=fn)
    if name in ('prepare', 'push', 'verify'):
        p.add_argument('version', type=lambda v: v if re.fullmatch(r'\d+\.\d+', v) else ap.error('VERSION looks like 1.02'))
    if name in ('scan', 'prepare', 'push'):
        p.add_argument('--accept', action='append', default=[], metavar='ID')
    if name == 'prepare':
        p.add_argument('--summary', required=True)
        p.add_argument('--trailer', required=True, help='the Co-Authored-By line for the version commits')
args = ap.parse_args()
args.fn(args)
