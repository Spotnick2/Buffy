#!/usr/bin/env python3
"""tests/test_check_package.py - tests/check_package.py against valid and broken packages (#88).

Each case builds a package from the repository at a commit (git blobs, as the
packagers do) and the library roots, breaks one thing, and expects the checker
to name it. The library roots are copied into plain folders first, so a
sibling checkout on another branch doesn't fail every case; the pin check has
its own cases on a throwaway git repository.

    python tests/test_check_package.py      (LIBGROUPBUFFS, LIBGLASS and LUA set,
                                             as tests/run.ps1 and CI do)
"""
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path

REPO = Path(os.environ.get('CHECK_PACKAGE_REPO') or Path(__file__).resolve().parent.parent)
CHECKER = Path(os.environ.get('CHECK_PACKAGE') or Path(__file__).resolve().parent / 'check_package.py')
spec = importlib.util.spec_from_file_location('check_package', CHECKER)
cp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cp)

LUA = os.environ.get('LUA') or shutil.which('lua5.1') or 'lua'
VERSION = 'v9.9.9'
OLD_TAG = 'v1.0.5'   # predates tests/package.txt and Family/


def git(*args, cwd=REPO):
    return subprocess.run(['git', '-C', str(cwd), *args], capture_output=True, check=True).stdout


class PackageTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp())
        cls.saved_env = {k: os.environ.get(k) for k in ('LIBGROUPBUFFS', 'LIBGLASS')}
        real = cp.library_roots(REPO)
        # Plain copies of what each library ships: the content under test, at
        # whatever commit the caller's roots hold, without their git state.
        result = cp.Result()
        reader = str(REPO / 'tests' / 'libfiles.lua')
        cls.roots = {}
        for folder, root in real.items():
            files = cp.library_files(result, LUA, reader, folder, root, real)
            assert files and not result.errors, f'{folder}: {result.errors}'
            copy = cls.tmp / 'libs' / folder
            for f in files:
                (copy / f).parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(root / f, copy / f)
            cls.roots[folder] = copy
        os.environ['LIBGROUPBUFFS'] = str(cls.roots['LibGroupBuffs-1.0'])
        os.environ['LIBGLASS'] = str(cls.roots['LibGlass-1.0'])
        cls.extras = REPO / 'tests' / 'package.txt'
        cls.count = 0

    @classmethod
    def tearDownClass(cls):
        for k, v in cls.saved_env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        shutil.rmtree(cls.tmp, ignore_errors=True)

    # A package as a packager would build it from `ref`.
    def build(self, ref='HEAD', version=VERSION, crlf=False, repo=REPO):
        type(self).count += 1
        out = self.tmp / f'pkg{self.count}'
        addon, externals = cp.parse_pkgmeta(git('show', f'{ref}:.pkgmeta', cwd=repo))
        toc = git('show', f'{ref}:{addon}.toc', cwd=repo)
        extras = cp.show(repo, ref, 'tests/package.txt') or self.extras.read_bytes()
        files = {f'{addon}.toc': cp.lf(toc).replace(cp.TOKEN.encode(), version.encode())}
        for f in [e for e in cp.toc_entries(toc) if not e.startswith('Libs/')] + cp.list_lines(extras):
            files[f] = git('show', f'{ref}:{f}', cwd=repo)
        result = cp.Result()
        reader = str(REPO / 'tests' / 'libfiles.lua')
        for path in externals:
            folder = path.split('/')[-1]
            for f in cp.library_files(result, LUA, reader, folder, self.roots[folder], self.roots):
                files[f'Libs/{folder}/{f}'] = (self.roots[folder] / f).read_bytes()
        for name, data in files.items():
            if crlf and cp.is_text(name):
                data = cp.lf(data).replace(b'\n', b'\r\n')
            target = out / addon / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        self.addon = addon
        return out

    def run_check(self, package, *extra, ref='HEAD', version=VERSION, repo=REPO):
        argv = [str(package), '--repo', str(repo), '--ref', ref, '--lua', LUA, *extra]
        if version is not None:
            argv += ['--version', version]
        return cp.check(argv)

    def passes(self, package, *extra, **kw):
        result = self.run_check(package, *extra, **kw)
        self.assertEqual(result.errors, [], 'expected a pass')
        return result

    def fails(self, package, pattern, *extra, **kw):
        result = self.run_check(package, *extra, **kw)
        self.assertTrue(result.errors, 'expected a failure')
        self.assertTrue(any(re.search(pattern, e) for e in result.errors),
                        f'no error matches {pattern!r}: {result.errors}')
        return result

    def toc(self, package):
        return package / self.addon / f'{self.addon}.toc'

    def edit_toc(self, package, change):
        path = self.toc(package)
        path.write_bytes(change(path.read_bytes()))

    def own_lua(self):
        toc = git('show', f'HEAD:{self.addon}.toc')
        return [e for e in cp.toc_entries(toc) if not e.startswith('Libs/') and e.endswith('.lua')]

    # --- valid packages --------------------------------------------------

    def test_lf_folder(self):
        result = self.passes(self.build())
        self.assertEqual(result.version, VERSION)

    def test_crlf_folder_as_bigwigs_writes(self):
        self.passes(self.build(crlf=True))

    def test_version_inferred_when_not_given(self):
        result = self.passes(self.build(), version=None)
        self.assertEqual(result.version, VERSION)

    def test_zip(self):
        folder = self.build(crlf=True)
        archive = self.tmp / f'pkg{self.count}.zip'
        with zipfile.ZipFile(archive, 'w') as z:
            for f in sorted(folder.rglob('*')):
                if f.is_file():
                    z.write(f, f.relative_to(folder).as_posix())
        self.passes(archive)

    def test_older_ref_with_extras(self):
        if subprocess.run(['git', '-C', str(REPO), 'rev-parse', '-q', '--verify', f'{OLD_TAG}^{{commit}}'],
                          capture_output=True).returncode != 0:
            self.skipTest(f'{OLD_TAG} is not in this clone')
        old = self.build(ref=OLD_TAG)
        self.passes(old, '--extras', str(self.extras), ref=OLD_TAG)
        # Without --extras, a ref older than tests/package.txt is refused.
        self.fails(old, r'package\.txt is not at', ref=OLD_TAG)
        # A package built from HEAD is not that release.
        self.fails(self.build(), r'differs from the source TOC|not expected|bytes differ',
                   '--extras', str(self.extras), ref=OLD_TAG)

    def test_real_staging(self):
        pwsh = shutil.which('pwsh')
        if not pwsh:
            self.skipTest('pwsh is not installed')
        shipped = [f for f in cp.toc_entries(git('show', 'HEAD:Buffy.toc')) if not f.startswith('Libs/')]
        shipped += ['Buffy.toc'] + cp.list_lines(self.extras.read_bytes())
        if git('status', '--porcelain', '--', *shipped).strip():
            self.skipTest('shipped files have uncommitted changes; Tools/package.ps1 stages the working tree')
        dest = self.tmp / 'staged'
        r = subprocess.run([pwsh, '-NoProfile', '-File', str(REPO / 'Tools' / 'package.ps1'),
                            '-Destination', str(dest), '-Lua', LUA,
                            '-Library', os.environ['LIBGROUPBUFFS'], '-LibGlass', os.environ['LIBGLASS']],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.addon = 'Buffy'
        self.passes(dest, version='dev')

    # --- the TOC ---------------------------------------------------------

    def test_omitted_load_line(self):
        pkg = self.build()
        line = self.own_lua()[-1].encode()
        self.edit_toc(pkg, lambda t: t.replace(line + b'\n', b''))
        self.fails(pkg, r'differs from the source TOC')

    def test_swapped_load_lines(self):
        pkg = self.build()
        a, b = (s.encode() for s in self.own_lua()[-2:])
        self.edit_toc(pkg, lambda t: t.replace(a + b'\n' + b + b'\n', b + b'\n' + a + b'\n'))
        self.fails(pkg, r'differs from the source TOC')

    def test_swapped_library_lines(self):
        pkg = self.build()

        def swap(t):
            lines = t.split(b'\n')
            libs = [i for i, s in enumerate(lines) if s.startswith(b'Libs')]
            self.assertGreaterEqual(len(libs), 2)
            i, j = libs[0], libs[1]
            lines[i], lines[j] = lines[j], lines[i]
            return b'\n'.join(lines)
        self.edit_toc(pkg, swap)
        self.fails(pkg, r'differs from the source TOC')

    def test_saved_variables_scope(self):
        pkg = self.build()
        self.edit_toc(pkg, lambda t: t.replace(b'## SavedVariables:', b'## SavedVariablesPerCharacter:', 1))
        self.fails(pkg, r'differs from the source TOC')

    def test_project_id(self):
        pkg = self.build()
        self.edit_toc(pkg, lambda t: re.sub(rb'(## X-Curse-Project-ID: \d+)', rb'\g<1>0', t))
        self.fails(pkg, r'differs from the source TOC')

    def test_wrong_version(self):
        self.fails(self.build(version='v9.9.8'), r'differs from the source TOC')

    def test_version_left_unreplaced(self):
        self.fails(self.build(version=cp.TOKEN), r'not filled in', version=None)

    def test_bom(self):
        pkg = self.build()
        self.edit_toc(pkg, lambda t: b'\xef\xbb\xbf' + t)
        self.fails(pkg, r'BOM')

    def test_mixed_line_endings(self):
        pkg = self.build(crlf=True)
        self.edit_toc(pkg, lambda t: t.replace(b'\r\n', b'\n', 1))
        self.fails(pkg, r'mixed line endings')

    def test_extra_final_newline(self):
        pkg = self.build()
        self.edit_toc(pkg, lambda t: t + b'\n')
        self.fails(pkg, r'differs from the source TOC')

    # --- the payload -----------------------------------------------------

    def test_substituted_own_lua(self):
        pkg = self.build()
        path = pkg / self.addon / self.own_lua()[0]
        path.write_bytes(path.read_bytes() + b'\n-- substituted\n')
        self.fails(pkg, re.escape(self.own_lua()[0]) + r': bytes differ')

    def test_extra_file(self):
        pkg = self.build()
        (pkg / self.addon / 'Extra.lua').write_bytes(b'-- extra\n')
        self.fails(pkg, r'not expected in the package: .*Extra\.lua')

    def test_missing_file(self):
        pkg = self.build()
        (pkg / self.addon / self.own_lua()[0]).unlink()
        self.fails(pkg, r'missing from the package')

    def test_repeated_zip_entry(self):
        # A bad TOC first and the right one last: unzip and release_files.sh read
        # the first, archive.read the last. The repeat itself must fail.
        folder = self.build()
        archive = self.tmp / f'pkg{self.count}-repeated.zip'
        toc_name = f'{self.addon}/{self.addon}.toc'
        with zipfile.ZipFile(archive, 'w') as z, warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)   # zipfile warns on the duplicate name
            z.writestr(toc_name, b'## Interface: 99999\n')
            for f in sorted(folder.rglob('*')):
                if f.is_file():
                    z.write(f, f.relative_to(folder).as_posix())
        self.fails(archive, r'more than once: .*' + re.escape(toc_name))

    def zip_with(self, folder, extra_dirs=(), extra_files=()):
        archive = self.tmp / f'pkg{self.count}-layout.zip'
        with zipfile.ZipFile(archive, 'w') as z:
            for d in extra_dirs:
                z.writestr(zipfile.ZipInfo(d), b'')
            for f in sorted(folder.rglob('*')):
                if f.is_file():
                    z.write(f, f.relative_to(folder).as_posix())
            for name, data in extra_files:
                z.writestr(name, data)
        return archive

    def test_parent_directory_entries_pass(self):
        # Packagers may write an entry for each folder; those are fine.
        folder = self.build()
        dirs = sorted({p.relative_to(folder).as_posix() + '/' for p in folder.rglob('*') if p.is_dir()})
        self.assertIn(f'{self.addon}/Libs/', dirs)
        self.passes(self.zip_with(folder, extra_dirs=dirs))

    def test_directory_entry_named_like_a_file(self):
        # `Buffy/Buffy.lua/` next to the file: can't both extract (Codex on Magely #98).
        folder = self.build()
        name = f'{self.addon}/{self.own_lua()[0]}'
        self.fails(self.zip_with(folder, extra_dirs=[name + '/']),
                   r'directory entry with the name of a file: ' + re.escape(name + '/'))

    def test_file_under_a_file(self):
        folder = self.build()
        name = f'{self.addon}/{self.own_lua()[0]}'
        self.fails(self.zip_with(folder, extra_files=[(name + '/x.lua', b'-- x\n')]),
                   re.escape(f'{name}/x.lua under the file {name}'))

    def test_directory_under_a_file(self):
        # Codex on #106: a directory entry under a file can't be created either.
        folder = self.build()
        name = f'{self.addon}/{self.own_lua()[0]}'
        self.fails(self.zip_with(folder, extra_dirs=[name + '/subdir/']),
                   re.escape(f'{name}/subdir/ under the file {name}'))

    def test_layout_checks_ignore_case(self):
        # Codex on Priestly #158: Windows sees Buffy.lua and BUFFY.LUA as one path.
        folder = self.build()
        name = f'{self.addon}/{self.own_lua()[0]}'
        upper = name.upper()
        self.assertNotEqual(upper, name)
        self.fails(self.zip_with(folder, extra_dirs=[upper + '/']),
                   r'directory entry with the name of a file: ' + re.escape(upper + '/'))
        self.fails(self.zip_with(folder, extra_dirs=[upper + '/sub/']),
                   re.escape(f'{upper}/sub/ under the file {name}'))

    def test_texture_scan_only_on_a_passing_package(self):
        # Codex on Priestly #158: the scan follows the staged XML's paths, so it
        # runs only when the library files equal the pinned ones.
        calls = []
        original = cp.packaged_textures
        cp.packaged_textures = lambda *a, **k: calls.append(a)
        try:
            self.passes(self.build())
            self.assertEqual(len(calls), 1, 'a passing package must be scanned')
            pkg = self.build()
            xml = pkg / self.addon / 'Libs' / 'LibGroupBuffs-1.0' / 'LibGroupBuffs-1.0.xml'
            xml.write_bytes(xml.read_bytes().replace(b'</Ui>', b'<Script file="..\\..\\..\\outside.lua"/></Ui>'))
            self.fails(pkg, r'LibGroupBuffs-1\.0\.xml: bytes differ')
            self.assertEqual(len(calls), 1, 'a failing package must not be scanned')
        finally:
            cp.packaged_textures = original

    def test_member_names_are_never_unpack_paths(self):
        # Codex on #106: a ZIP name under Libs/ that is a rooted path must not be
        # written where it points. Only expected library files are staged.
        folder = self.build()
        target = (self.tmp / f'escaped{self.count}.txt').resolve()
        name = f'{self.addon}/Libs/{target.as_posix()}'
        self.fails(self.zip_with(folder, extra_files=[(name, b'escaped\n')]), r'not expected in the package')
        self.assertFalse(target.exists(), f'{target} was written by the check')

    def test_corrupt_member_data_fails_cleanly(self):
        # Codex on #106: a readable directory with damaged deflate data raises
        # zlib.error, which must be a failure, not a traceback.
        folder = self.build()
        archive = self.tmp / f'pkg{self.count}-corrupt.zip'
        with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as z:
            for f in sorted(folder.rglob('*')):
                if f.is_file():
                    z.write(f, f.relative_to(folder).as_posix())
        with zipfile.ZipFile(archive) as z:
            info = max(z.infolist(), key=lambda i: i.compress_size)
        data = bytearray(archive.read_bytes())
        start = info.header_offset + 30 + int.from_bytes(data[info.header_offset + 26:info.header_offset + 28], 'little') \
            + int.from_bytes(data[info.header_offset + 28:info.header_offset + 30], 'little')
        data[start:start + 8] = b'\xff' * 8   # block type 3: invalid in deflate
        archive.write_bytes(bytes(data))
        self.fails(archive, r'unreadable')

    def test_unreadable_zip_fails_cleanly(self):
        archive = self.tmp / f'pkg{self.count}-broken.zip'
        archive.write_bytes(b'PK\x03\x04 not a zip')
        self.fails(archive, r'unreadable')

    def test_packaged_glass_lacks_a_drawn_texture(self):
        # A texture LibGroupBuffs draws but the packaged LibGlass lacks, while the
        # checkout still has it (Codex on Wildly #83): read the packaged pair.
        folder = self.build()
        actual, _ = cp.read_package(folder)
        libfiles = git('show', 'HEAD:tests/libfiles.lua')
        ok = cp.Result()
        cp.packaged_textures(ok, LUA, libfiles, self.addon, actual, set(actual))
        self.assertEqual(ok.errors, [])
        gone = f'{self.addon}/Libs/LibGlass-1.0/Media/bar_mask.tga'
        self.assertIn(gone, actual)
        del actual[gone]
        bad = cp.Result()
        cp.packaged_textures(bad, LUA, libfiles, self.addon, actual, set(actual) | {gone})
        self.assertTrue(any('draws Media/bar_mask.tga' in e for e in bad.errors), bad.errors)

    def test_toc_library_without_external(self):
        # A ref whose .pkgmeta lost the LibGlass external while its TOC still
        # loads LibGlass: a package without LibGlass must not pass.
        clone = self.tmp / f'clone{self.count}'
        subprocess.run(['git', 'clone', '-q', '--shared', str(REPO), str(clone)], check=True, capture_output=True)
        meta = clone / '.pkgmeta'
        text = meta.read_text(encoding='utf-8')
        cut = re.sub(r'\n  Libs/LibGlass-1\.0:\n(    [^\n]*\n)+', '\n', text)
        self.assertNotEqual(cut, text, 'the LibGlass external was not found in .pkgmeta')
        meta.write_text(cut, encoding='utf-8')
        git('-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qam', 'drop LibGlass', cwd=clone)
        pkg = self.build(repo=clone)
        self.assertFalse((pkg / self.addon / 'Libs' / 'LibGlass-1.0').exists())
        self.fails(pkg, r'loads Libs/LibGlass-1\.0/LibGlass-1\.0\.xml, but no \.pkgmeta external', repo=clone)

    def test_library_byte(self):
        pkg = self.build()
        path = pkg / self.addon / 'Libs' / 'LibGroupBuffs-1.0' / 'LibGroupBuffs.lua'
        data = bytearray(path.read_bytes())
        data[-2] ^= 1
        path.write_bytes(bytes(data))
        self.fails(pkg, r'LibGroupBuffs\.lua: bytes differ from the library root')

    def test_library_license_missing(self):
        pkg = self.build()
        (pkg / self.addon / 'Libs' / 'LibGroupBuffs-1.0' / 'LICENSE').unlink()
        self.fails(pkg, r'missing from the package: .*LibGroupBuffs-1\.0/LICENSE')

    def test_license_added_when_the_reader_omits_it(self):
        # The standalones' libfiles.lua leave LibGroupBuffs' LICENSE out of its
        # ship list (Wildly's CI echoed it separately); the checker adds it.
        reader = self.tmp / 'reader-without-license.lua'
        reader.write_text('print("LibGroupBuffs-1.0.xml")\nprint("LibGroupBuffs.lua")\n')
        result = cp.Result()
        files = cp.library_files(result, LUA, str(reader), 'LibGroupBuffs-1.0',
                                 self.roots['LibGroupBuffs-1.0'], self.roots)
        self.assertEqual(result.errors, [])
        self.assertEqual(files, ['LibGroupBuffs-1.0.xml', 'LibGroupBuffs.lua', 'LICENSE'])

    # --- library roots ---------------------------------------------------

    def test_library_root_pin(self):
        _, externals = cp.parse_pkgmeta(git('show', 'HEAD:.pkgmeta'))
        pin = externals['Libs/LibGroupBuffs-1.0'].get('tag') or externals['Libs/LibGroupBuffs-1.0'].get('commit')
        root = self.tmp / 'lgb-git'
        shutil.copytree(self.roots['LibGroupBuffs-1.0'], root)
        g = ['-c', 'user.name=t', '-c', 'user.email=t@t', '-c', 'core.autocrlf=false']
        git('init', '-q', cwd=root)
        git('add', '-A', cwd=root)
        git(*g, 'commit', '-qm', 'pin', cwd=root)
        git('tag', pin, cwd=root)
        pkg = self.build()
        os.environ['LIBGROUPBUFFS'] = str(root)
        try:
            result = self.passes(pkg)
            self.assertFalse(any('LibGroupBuffs-1.0' in n for n in result.notes), result.notes)
            lua = root / 'LibGroupBuffs.lua'
            lua.write_bytes(lua.read_bytes() + b'\n-- local edit\n')
            self.fails(pkg, r'local changes to shipped files')
            git(*g, 'commit', '-qam', 'off the pin', cwd=root)
            self.fails(pkg, r'not the pin ' + re.escape(pin))
        finally:
            os.environ['LIBGROUPBUFFS'] = str(self.roots['LibGroupBuffs-1.0'])

    def test_plain_root_gets_a_notice(self):
        result = self.passes(self.build())
        self.assertTrue(any('not a git checkout' in n for n in result.notes), result.notes)


if __name__ == '__main__':
    unittest.main(verbosity=1)
