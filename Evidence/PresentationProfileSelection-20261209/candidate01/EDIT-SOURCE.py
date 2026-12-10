import subprocess,pathlib,hashlib,json,datetime
root=pathlib.Path("/mnt/development/projects/worktrees/hanlin-profile-selection-consistency-3be487f3")
base="82b6bdcf6409d5d0fe02392e15fc3fe54c810959"
paths=[
"Packages/HanlinPresentationSDK/Sources/HanlinPresentationKit/PresentationProfile.swift",
"Packages/HanlinPresentationSDK/Tests/HanlinPresentationKitTests/PresentationScopeTests.swift",
"Packages/HanlinPresentationSDK/Tests/HanlinPresentationKitTests/HostSurfaceDescriptorTests.swift"]
expected=[
"4ec72603c1e300e4551faf24073e3c62807b16877b2070c29712397ea141e3f4",
"0ba62c7fbbbe6c72ae60c9bd4d5bf0ed5832a75b083d1a714042195743886ac9",
"14e5867688e86df3136973613ad1243c3899dfbb016b52adb48fe5290faa2d66"]
def git(*args):
 return subprocess.run(["git","--no-optional-locks","-C",str(root),*args],capture_output=True,check=True,timeout=8).stdout
assert git("rev-parse","HEAD").decode().strip()==base
assert git("status","--porcelain=v1","--untracked-files=all")==b""
original={p:(root/p).read_bytes() for p in paths}
for p,h in zip(paths,expected):
 assert hashlib.sha256(original[p]).hexdigest()==h,p
 assert original[p]==git("show","HEAD:"+p),p
source_old=r'''        guard let profile = host.availableProfiles.first(where: { $0.reference == reference }) else {
            throw PresentationResolutionError.profileUnavailable
        }
        let shell = try ShellRegistry(host.shells).shell(profile.shellID)
'''
source_new=r'''        guard let profile = host.availableProfiles.first(where: { $0.reference == reference }) else {
            throw PresentationResolutionError.profileUnavailable
        }
        if host.availableProfiles.contains(where: { $0.reference == reference && $0 != profile }) {
            throw PresentationResolutionError.duplicateRegistration(reference.key)
        }
        let shell = try ShellRegistry(host.shells).shell(profile.shellID)
'''
scope_add=r'''
@Test(arguments: [false, true])
func conflictingSelectedProfileDefinitionsFailInEitherOrder(_ reversed: Bool) throws {
    let originalHost = host()
    let original = try #require(originalHost.availableProfiles.first)
    let conflicting = PresentationProfile(id: original.id, version: original.version,
        shellID: original.shellID, catalogIDs: original.catalogIDs, themeID: "alternate",
        motionPresetID: original.motionPresetID, answerMode: original.answerMode,
        capabilities: original.capabilities, renderTargets: original.renderTargets,
        sourcePresentation: original.sourcePresentation)
    #expect(conflicting.reference == original.reference && conflicting != original)
    let conversationID = UUID()
    for profile in [original, conflicting] {
        let validHost = hostWithProfiles([profile], replacing: originalHost)
        #expect(try ProfileResolver.resolve(host: validHost, conversationID: conversationID).profile == profile)
    }
    let candidate = hostWithProfiles(reversed ? [conflicting, original] : [original, conflicting],
                                    replacing: originalHost)
    let decoded = try JSONDecoder().decode(HostPresentationDescriptor.self,
        from: JSONEncoder().encode(candidate))
    for candidateHost in [candidate, decoded] {
        #expect(throws: PresentationResolutionError.duplicateRegistration(original.reference.key)) {
            try ProfileResolver.resolve(host: candidateHost, conversationID: conversationID)
        }
    }
}

@Test func identicalSelectedProfileDefinitionsPreserveResolvedSnapshot() throws {
    let originalHost = host(targets: [.swiftui])
    let profile = try #require(originalHost.availableProfiles.first)
    let conversationID = UUID()
    let expected = try ProfileResolver.resolve(host: originalHost, conversationID: conversationID)
    let candidate = hostWithProfiles([profile, profile], replacing: originalHost)
    let decoded = try JSONDecoder().decode(HostPresentationDescriptor.self,
        from: JSONEncoder().encode(candidate))
    for candidateHost in [candidate, decoded] {
        #expect(try ProfileResolver.resolve(host: candidateHost, conversationID: conversationID) == expected)
    }
}

@Test func distinctProfileVersionsRemainIndependentlySelectable() throws {
    let originalHost = host()
    let original = try #require(originalHost.availableProfiles.first)
    let next = PresentationProfile(id: original.id, version: original.version + 1,
        shellID: original.shellID, catalogIDs: original.catalogIDs, themeID: "next",
        motionPresetID: original.motionPresetID, answerMode: original.answerMode,
        capabilities: original.capabilities, renderTargets: original.renderTargets,
        sourcePresentation: original.sourcePresentation)
    let candidate = hostWithProfiles([next, original], replacing: originalHost)
    let conversationID = UUID()
    let previous = try ProfileResolver.resolve(host: candidate, conversationID: conversationID)
    let selected = try ProfileResolver.resolve(host: candidate, conversationID: conversationID,
        assignment: .init(conversationID: conversationID, profile: next.reference))
    #expect(previous.profile == original)
    #expect(selected.profile == next)
    #expect(previous.capabilities == ["read"] && selected.capabilities == ["read"])
    #expect(previous.renderTargets == selected.renderTargets)
}

@Test func conflictsForUnselectedProfilesLeaveSelectedSnapshotUnchanged() throws {
    let originalHost = host()
    let selected = try #require(originalHost.availableProfiles.first)
    let other = PresentationProfile(id: "other", shellID: selected.shellID,
        catalogIDs: selected.catalogIDs)
    let conflictingOther = PresentationProfile(id: other.id, shellID: other.shellID,
        catalogIDs: other.catalogIDs, themeID: "alternate")
    #expect(other.reference == conflictingOther.reference && other != conflictingOther)
    let candidate = hostWithProfiles([other, selected, conflictingOther], replacing: originalHost)
    let conversationID = UUID()
    let expected = try ProfileResolver.resolve(host: originalHost, conversationID: conversationID)
    #expect(try ProfileResolver.resolve(host: candidate, conversationID: conversationID) == expected)
}

private func hostWithProfiles(_ profiles: [PresentationProfile],
                              replacing original: HostPresentationDescriptor) -> HostPresentationDescriptor {
    .init(appID: original.appID, defaultProfile: original.defaultProfile,
        availableProfiles: profiles, catalogProviders: original.catalogProviders,
        shells: original.shells, hostCapabilities: original.hostCapabilities,
        renderTargets: original.renderTargets, surface: original.surface,
        contentProfiles: original.contentProfiles)
}
'''
surface_add=r'''    @Test(arguments: [false, true])
    func selectedProfileConflictsRespectContentAndExplicitPrecedence(_ reversed: Bool) throws {
        let originalHost = host(bindings: [.init(.torah, profile: .init("torah"))])
        let standard = try #require(originalHost.availableProfiles.first { $0.id == "standard" })
        let torah = try #require(originalHost.availableProfiles.first { $0.id == "torah" })
        let conflicting = PresentationProfile(id: torah.id, version: torah.version,
            shellID: torah.shellID, catalogIDs: torah.catalogIDs, themeID: "alternate",
            motionPresetID: torah.motionPresetID, answerMode: torah.answerMode,
            capabilities: torah.capabilities, renderTargets: torah.renderTargets,
            sourcePresentation: torah.sourcePresentation)
        #expect(torah.reference == conflicting.reference && torah != conflicting)
        let id = UUID()
        let validHost = hostWithProfiles([standard, conflicting], replacing: originalHost)
        #expect(try ProfileResolver.resolve(host: validHost, conversationID: id,
            contentKind: .torah).profile == conflicting)
        let candidate = hostWithProfiles(
            reversed ? [conflicting, standard, torah] : [torah, standard, conflicting],
            replacing: originalHost)
        #expect(throws: PresentationResolutionError.duplicateRegistration(torah.reference.key)) {
            try ProfileResolver.resolve(host: candidate, conversationID: id, contentKind: .torah)
        }
        #expect(throws: PresentationResolutionError.duplicateRegistration(torah.reference.key)) {
            try ProfileResolver.resolve(host: candidate, conversationID: id,
                assignment: .init(conversationID: id, profile: torah.reference), contentKind: .research)
        }
        let expected = try ProfileResolver.resolve(host: originalHost, conversationID: id,
            assignment: .init(conversationID: id, profile: standard.reference), contentKind: .torah)
        let explicit = try ProfileResolver.resolve(host: candidate, conversationID: id,
            assignment: .init(conversationID: id, profile: standard.reference), contentKind: .torah)
        #expect(explicit == expected)
    }

    @Test func identicalProfileDefinitionsPreserveContentAndExplicitSelection() throws {
        let originalHost = host(bindings: [.init(.torah, profile: .init("torah"))])
        let torah = try #require(originalHost.availableProfiles.first { $0.id == "torah" })
        let candidate = hostWithProfiles(originalHost.availableProfiles + [torah], replacing: originalHost)
        let id = UUID()
        let expected = try ProfileResolver.resolve(host: originalHost, conversationID: id, contentKind: .torah)
        let content = try ProfileResolver.resolve(host: candidate, conversationID: id, contentKind: .torah)
        let explicit = try ProfileResolver.resolve(host: candidate, conversationID: id,
            assignment: .init(conversationID: id, profile: torah.reference), contentKind: .research)
        #expect(content == expected)
        #expect(explicit == expected)
    }

    private func hostWithProfiles(_ profiles: [PresentationProfile],
                                  replacing original: HostPresentationDescriptor) -> HostPresentationDescriptor {
        .init(appID: original.appID, defaultProfile: original.defaultProfile,
            availableProfiles: profiles, catalogProviders: original.catalogProviders,
            shells: original.shells, hostCapabilities: original.hostCapabilities,
            renderTargets: original.renderTargets, surface: original.surface,
            contentProfiles: original.contentProfiles)
    }

'''
surface_anchor="    private func host(surface: HostSurfaceDescriptor? = nil,\n"
text0=original[paths[0]].decode(); assert text0.count(source_old)==1
text2=original[paths[2]].decode(); assert text2.count(surface_anchor)==1
candidate={
 paths[0]:text0.replace(source_old,source_new,1).encode(),
 paths[1]:original[paths[1]]+scope_add.encode(),
 paths[2]:text2.replace(surface_anchor,surface_add+surface_anchor,1).encode()
}
assert candidate[paths[0]].replace(source_new.encode(),source_old.encode(),1)==original[paths[0]]
assert candidate[paths[1]][:-len(scope_add.encode())]==original[paths[1]]
assert candidate[paths[2]].replace(surface_add.encode(),b"",1)==original[paths[2]]
for p in paths:(root/p).write_bytes(candidate[p])
diff=git("diff","--",*paths)
check=subprocess.run(["git","--no-optional-locks","-C",str(root),"diff","--check","--",*paths],capture_output=True,text=True,timeout=8)
assert check.returncode==0,check.stdout+check.stderr
changed=git("diff","--name-only").decode().splitlines()
assert set(changed)==set(paths),changed
print(json.dumps({
 "atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"worktree":str(root),"baseCommit":base,
 "changedFiles":changed,"rows":[{"path":p,"originalBytes":len(original[p]),"originalSHA256":hashlib.sha256(original[p]).hexdigest(),"candidateBytes":len(candidate[p]),"candidateSHA256":hashlib.sha256(candidate[p]).hexdigest()} for p in paths],
 "sourceReversalsExact":True,"allOriginalTestFileBytesRestored":True,
 "diffCheck":{"returncode":check.returncode,"stdout":check.stdout,"stderr":check.stderr},
 "productPatch":{"bytes":len(diff),"sha256":hashlib.sha256(diff).hexdigest(),"text":diff.decode()},
 "swiftTests":"NOT_RUN","MacCalls":0
},ensure_ascii=False))

