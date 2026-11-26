// Початкове налаштування Jenkins (виконується один раз з /var/lib/jenkins/init.groovy.d/).
// Створює облікові дані SSH, агента build-worker з міткою linux-python
// і задачу lifedays-pipeline, що бере Jenkinsfile з репозиторію GitHub.
import jenkins.model.Jenkins
import hudson.model.Node
import hudson.slaves.DumbSlave
import hudson.plugins.sshslaves.SSHLauncher
import hudson.plugins.sshslaves.verifiers.ManuallyTrustedKeyVerificationStrategy
import com.cloudbees.plugins.credentials.CredentialsScope
import com.cloudbees.plugins.credentials.CredentialsProvider
import com.cloudbees.plugins.credentials.SystemCredentialsProvider
import com.cloudbees.plugins.credentials.domains.Domain
import com.cloudbees.jenkins.plugins.sshcredentials.impl.BasicSSHUserPrivateKey
import hudson.plugins.git.GitSCM
import hudson.plugins.git.BranchSpec
import org.jenkinsci.plugins.workflow.job.WorkflowJob
import org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition

def j = Jenkins.get()
def keyDir = new File(j.rootDir, 'init-keys')
if (!keyDir.exists()) { println 'jenkins-setup: nothing to do'; return }

def store = SystemCredentialsProvider.getInstance().getStore()
def addKey = { String id, String user, String file, String desc ->
    def f = new File(keyDir, file)
    def cred = new BasicSSHUserPrivateKey(CredentialsScope.GLOBAL, id, user,
        new BasicSSHUserPrivateKey.DirectEntryPrivateKeySource(f.text), '', desc)
    def old = CredentialsProvider.lookupCredentials(BasicSSHUserPrivateKey, j, null, null).find { it.id == id }
    if (old) store.updateCredentials(Domain.global(), old, cred) else store.addCredentials(Domain.global(), cred)
    println "jenkins-setup: credential ${id}"
}
addKey('worker-ssh', 'student', 'id_ed25519', 'SSH: jenkins-master -> build-worker (student@192.168.56.103)')
addKey('deploy-ssh', 'deploy', 'id_ed25519', 'SSH: build-worker -> deploy-server (deploy@192.168.56.104)')
addKey('github-ssh', 'git', 'github_jenkins', 'GitHub deploy key (read-only)')

// агент build-worker
def launcher = new SSHLauncher('192.168.56.103', 22, 'worker-ssh')
launcher.setSshHostKeyVerificationStrategy(new ManuallyTrustedKeyVerificationStrategy(false))
def agent = new DumbSlave('build-worker', '/home/student/jenkins', launcher)
agent.setNodeDescription('Jenkins worker: Ubuntu 24.04, Python 3.12, Java 21')
agent.setNumExecutors(2)
agent.setLabelString('linux-python')
agent.setMode(Node.Mode.EXCLUSIVE)
def oldAgent = j.getNode('build-worker')
if (oldAgent) j.removeNode(oldAgent)
j.addNode(agent)
println 'jenkins-setup: agent build-worker'

// диспетчер сам збірок не виконує
j.setNumExecutors(0)

// перше підключення до GitHub по SSH приймає ключ хоста
try {
    def cls = Class.forName('org.jenkinsci.plugins.gitclient.GitHostKeyVerificationConfiguration', true, j.pluginManager.uberClassLoader)
    def acc = Class.forName('org.jenkinsci.plugins.gitclient.verifier.AcceptFirstConnectionStrategy', true, j.pluginManager.uberClassLoader)
    def cfg = j.getDescriptorByType(cls)
    cfg.setSshHostKeyVerificationStrategy(acc.getDeclaredConstructor().newInstance())
    cfg.save()
    println 'jenkins-setup: git host key strategy = accept first connection'
} catch (e) { println "jenkins-setup: git host key strategy not set: ${e}" }

// задача Pipeline з Jenkinsfile у репозиторії
def repoUrl = new File(keyDir, 'repo_url').text.trim()
def scm = new GitSCM(GitSCM.createRepoList(repoUrl, 'github-ssh'), [new BranchSpec('*/main')], null, null, [])
def flow = new CpsScmFlowDefinition(scm, 'Jenkinsfile')
flow.setLightweight(true)
def job = j.getItem('lifedays-pipeline') ?: j.createProject(WorkflowJob, 'lifedays-pipeline')
job.setDescription('LifeDays CI/CD: GitHub -> build-worker (tests, package) -> deploy-server 192.168.56.104')
job.setDefinition(flow)
job.save()
println "jenkins-setup: job lifedays-pipeline <- ${repoUrl}"

j.save()
keyDir.deleteDir()
println 'jenkins-setup: done'
