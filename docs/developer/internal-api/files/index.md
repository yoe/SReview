# Files API

**Audience:** developers who read, write, or add storage backends for SReview
media.

The Files API hides the storage backend behind two kinds of objects:

- a **collection** is a container of files, like a directory. Each file object
  in the collection has a URL made from the collection's `baseurl`, a slash,
  and the file's relative name;
- a **file access object** represents one file in that collection and is
  either a read object or a write object.

Application code must use these objects instead of opening paths under
`inputglob`, `pubdir`, `outputdir`, or an extra collection directly. The
`accessmethods` configuration chooses the implementation for each collection.

For the user-facing storage rules, see
[Files and collections](../../../reference/files/index.md).

## Creating a collection

Use [`SReview::Files::Factory`](factory.md):

```perl
use SReview::Config::Common;
use SReview::Files::Factory;

my $config = SReview::Config::Common::setup;

my $output = SReview::Files::Factory->create(
    'output',
    $config->get('outputdir'),
);
```

`create` takes the collection name and its base value. For `input`, the base
is the `inputglob` pattern and the factory uses it as a glob pattern. For the
other collections, the base is a directory, bucket, or URL, and the factory
uses it as `baseurl`.

The collection name must have an entry in `accessmethods`. A missing entry is
an error; SReview does not silently fall back to local storage.

## Collection objects

The base collection class is documented in
[`SReview::Files::Collection::Base`](collection.md). The main properties and
methods are:

| Name | Meaning |
|---|---|
| `baseurl` | Collection root path or URL. |
| `globpattern` | Pattern used by some implementations to enumerate files. |
| `fileclass` | The access class used for files in this collection. |
| `collection_name` | Name used in diagnostics. |
| `children` | Lazy list of files and subcollections. |
| `get_file` | Create a read object for an existing file. |
| `add_file` | Create a write object for a new or replaced file. |
| `has_file` | Check whether a relative name exists. |
| `delete_files` | Delete files by absolute names or relative names. |
| `delete` | Delete the collection contents. |

`get_file` and `add_file` accept the access object's properties, including
`relname`. They are mutually exclusive:

- use `get_file` when you are going to consume or read the file; it sets
  `create` to false;
- use `add_file` when you are going to create or replace the file; it sets
  `create` to true.

The same file object cannot be used for both reading and writing. A file is
either opened for reading through `get_file` or opened for writing through
`add_file`.

The default `has_file` searches `children`. Backends with an efficient
existence check should override it. `delete_files` removes files that share a
prefix with one of the requested names and warns when a requested prefix does
not exist.

## File access objects

The base access class is documented in
[`SReview::Files::Access::Base`](access.md). The main properties and methods
are:

| Name | Meaning |
|---|---|
| `relname` | File path inside the collection. |
| `filename` | Local path for reading or writing. |
| `basepath` | Local base path used by the implementation. |
| `create` | True for a write object, false for a read object. A file object cannot do both. |
| `is_stored` | Whether a written file has been stored. |
| `valid_path_filename` | Local path that ends with `relname`, for commands that need the relative layout. |
| `store_file` | Write or upload the file and mark it stored. |
| `delete` | Delete the file. |

`filename` is the path to pass to a local media tool. For a remote backend it
may be a downloaded temporary file or a temporary file to upload. It is not
required to end with `relname`.

`valid_path_filename` must end with `relname`, but may do so through a
symlink. Use it when a command needs the collection-relative directory
structure.

Writing follows this pattern:

```perl
my $file = $collection->add_file(relname => 'output/example.txt');
open my $fh, '>', $file->filename or die "could not write: $!\n";
print {$fh} "example\n";
close $fh or die "could not close: $!\n";
$file->store_file;
```

For read-only backends, `store_file` and `delete` may not be implemented.
Collection listing and file creation are optional capabilities; the backend
documentation should state which operations it supports.

## Backends

The implementation is selected by the value in `accessmethods`:

| Value | Class suffix | Capabilities |
|---|---|---|
| `direct` | `direct` | Read, write, list. |
| `S3` | `S3` | Read, write, list. |
| `SFTP` | `SFTP` | Read, write, list. |
| `HTTP` | `HTTP` | Read only; no listing. |
| `HTTP::nginx::JSON` | `HTTP::nginx::JSON` | Read and list; no write. |

The backend-specific behavior and configuration are in
[Files and collections](../../../reference/files/index.md). The collection
and access base pages describe the contract every backend implements.

## Writing a backend

A backend needs a collection class and an access class:

1. Subclass `SReview::Files::Collection::Base` and set `fileclass` to the
   access class.
2. Implement `_probe_children` when the backend can list files.
3. Override `has_file` when an efficient existence check is available.
4. Subclass `SReview::Files::Access::Base`.
5. Implement `_get_file` to return a readable local path or a path to write
   when `create` is true.
6. Implement `store_file` and `delete` when the backend supports writing.
7. Implement `valid_path_filename` when commands need the relative layout.
8. Add the class suffix to `accessmethods` and, for extra collections, to
   `extra_collections`.
9. Test list, read, create, store, and delete through the factory.

See the [state action recipe](../../extension-recipes.md#use-the-files-api-never-direct-paths)
for the application-side pattern, and the
[testing guide](../../testing.md) for the test layout.

## See also

- [`SReview::Files::Base`](base.md)
- [`SReview::Files::Base`](base.md)
- [`SReview::Files::Factory`](factory.md)
- [`SReview::Files::Collection::Base`](collection.md)
- [`SReview::Files::Access::Base`](access.md)
- [Files and collections](../../../reference/files/index.md)
- [Internal API overview](../index.md)
- [Architecture and module map](../../architecture.md)
- [Add a state action](../../extension-recipes.md#use-the-files-api-never-direct-paths)
